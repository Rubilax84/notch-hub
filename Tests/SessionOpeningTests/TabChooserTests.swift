@testable import SessionOpening
import Dispatch
import Foundation
import SystemWatch
import Testing
import TestSupport

@MainActor
struct TabChooserTests {
    /// A terminal that says what it is told to say. It stands in a search or in the question of macOS until it is let go.
    private final class Terminal: TerminalTabs, @unchecked Sendable { // under `lock`
        let app = "org.example.terminal", name = "Terminal"
        private let lock = NSLock()
        private var consent: Consent, answer: Consent, found: TabSearch, log: [String] = []
        private let search = DispatchSemaphore(value: 0), question = DispatchSemaphore(value: 0)

        init(_ consent: Consent = .given, answer: Consent = .given, found: TabSearch = .chosen) { (self.consent, self.answer, self.found) = (consent, answer, found) }

        var calls: [String] { lock.withLock { log } }
        func letSearchGo() { search.signal() }
        func answerQuestion() { question.signal() }

        func consent(of processID: Int32, asks: Bool) -> Consent {
            guard asks else { return lock.withLock { consent } }
            lock.withLock { log.append("ask \(processID)") }
            question.wait()
            return lock.withLock { consent = answer; return answer }
        }

        func choose(_ terminal: String, in processID: Int32, until end: ContinuousClock.Instant) -> TabSearch {
            lock.withLock { log.append("\(terminal) in \(processID)\(Thread.isMainThread ? " on the main thread" : "")") }
            search.wait()
            return lock.withLock { found }
        }
    }

    private final class Processes: TerminalFinding, @unchecked Sendable { // on the main thread only
        var terminals = [Int32(5): ProcessTerminal(path: "/dev/ttys005", started: .distantPast), 6: ProcessTerminal(path: "/dev/ttys006", started: .distantPast)]
        func terminal(of processID: Int32) -> ProcessTerminal? { terminals[processID] }
    }

    @MainActor private final class Desk {
        let terminal: Terminal, processes = Processes(), chooser: TabChooser
        var shown: [String] = []

        init(_ terminal: Terminal, limit: Duration = .seconds(60)) {
            self.terminal = terminal
            chooser = TabChooser([terminal], processes, limit: limit)
        }

        func click(_ process: Int32, in app: String? = "org.example.terminal") {
            chooser.show(process, in: OwnerApp(id: app, processID: 77) { [weak self] in self?.shown.append(app ?? "nameless") })
        }
    }

    private let app = "org.example.terminal"

    @Test func theTabIsChosenBeforeTheAppComesToTheFront() async {
        let desk = Desk(Terminal())
        desk.click(5)
        #expect(await eventually { desk.terminal.calls == ["/dev/ttys005 in 77"] } && desk.shown == [], "and nobody waits for it")
        desk.terminal.letSearchGo()
        #expect(await eventually { desk.shown == [app] })
    }

    @Test(arguments: [TabSearch.notThere, .ambiguous, .late, .failed(-600)]) func withoutATabTheAppComesAsEver(found: TabSearch) async {
        let desk = Desk(Terminal(found: found))
        desk.terminal.letSearchGo()
        desk.click(5)
        #expect(await eventually { desk.shown == [app] })
    }

    @Test(arguments: [Consent.refused, .unknown]) func withoutConsentNothingIsAskedAndTheAppComes(consent: Consent) async {
        let desk = Desk(Terminal(consent))
        desk.click(5)
        #expect(await eventually { desk.shown == [app] } && desk.terminal.calls == [])
    }

    @Test func anotherAppOrNoTerminalIsAsEver() {
        let desk = Desk(Terminal())
        desk.click(5, in: "org.example.editor")
        desk.click(5, in: nil)
        desk.click(9)
        #expect(desk.shown == ["org.example.editor", "nameless", app] && desk.terminal.calls == [])
    }

    @Test func aTerminalThatHangsHoldsNobodyUp() async throws {
        let desk = Desk(Terminal(), limit: .milliseconds(50))
        desk.click(5)
        #expect(await eventually { desk.shown == [app] })
        desk.click(6)
        #expect(desk.shown == [app, app] && desk.terminal.calls.count == 1, "it comes again, and nothing new is asked")
        desk.terminal.letSearchGo()
        #expect(await eventually { desk.shown.count == 3 }, "it has another tab now")
    }

    @Test func whatIsFoundTooLateToHelpBringsNothingUpAgain() async throws {
        let desk = Desk(Terminal(found: .late), limit: .milliseconds(50))
        desk.click(5)
        #expect(await eventually { desk.shown == [app] })
        desk.terminal.letSearchGo()
        #expect(await eventually { !desk.chooser.isUnderWay } && desk.shown == [app])
    }

    @Test func aSecondClickStartsNothingNew() async {
        let desk = Desk(Terminal())
        desk.click(5)
        #expect(await eventually { desk.terminal.calls.count == 1 })
        desk.click(6)
        #expect(desk.shown == [])
        desk.terminal.letSearchGo()
        #expect(await eventually { !desk.chooser.isUnderWay } && desk.shown == [app] && desk.terminal.calls.count == 1)
        desk.terminal.letSearchGo()
        desk.click(6)
        #expect(await eventually { desk.shown.count == 2 } && desk.terminal.calls.last == "/dev/ttys006 in 77", "the next one counts again")
    }

    @Test func theFirstClickIsAsEverWhileMacOSAsksAndThenHasItsTab() async {
        let desk = Desk(Terminal(.undecided))
        desk.click(5)
        #expect(await eventually { desk.terminal.calls == ["ask 77"] } && desk.shown == [app])
        desk.click(6)
        #expect(desk.shown == [app, app] && desk.terminal.calls.count == 1, "one question is enough")
        desk.terminal.letSearchGo()
        desk.terminal.answerQuestion()
        #expect(await eventually { desk.shown.count == 3 } && desk.terminal.calls == ["ask 77", "/dev/ttys005 in 77"])
    }

    @Test func aNoIsFinal() async {
        let desk = Desk(Terminal(.undecided, answer: .refused))
        desk.terminal.answerQuestion()
        desk.click(5)
        #expect(await eventually { !desk.chooser.isUnderWay } && desk.terminal.calls == ["ask 77"] && desk.shown == [app], "no second question, and no search")
    }

    /// The number of the session's process is another's by the time the user has answered.
    @Test func aYesForASessionThatIsOverShowsNoTab() async {
        let desk = Desk(Terminal(.undecided))
        desk.click(5)
        #expect(await eventually { desk.terminal.calls == ["ask 77"] })
        desk.processes.terminals[5] = ProcessTerminal(path: "/dev/ttys005", started: .now)
        desk.terminal.answerQuestion()
        desk.terminal.letSearchGo() // should it look all the same
        #expect(await eventually { !desk.chooser.isUnderWay } && desk.terminal.calls == ["ask 77"] && desk.shown == [app])
    }
}
