import AgentsFeature
import AppKit
import Core
import Foundation
import HubKit
@testable import NotchHub
@testable import NotchShell
@testable import PhoneRelay
import PhoneWords
import Reaching
@testable import SettingsWindow
import SpokenWords
import SwiftUI
import Testing
import TestSupport

@MainActor @Suite(.timeLimit(.minutes(1)))
struct PhoneDeskTests {
    @MainActor
    private final class Bench {
        let scratch: ScratchSettings, choices: PhoneChoices
        let line = FakeLine(), keeper: FakeKeeping, hub = FakeHub(), presence = FakePresence(), clock = TestClock(), pace = TestClock()
        private(set) lazy var desk = PhoneDesk(choices, line, keeper, presence, time: .init(clock), pace: .init(pace), now: { Date(timeIntervalSince1970: 1_800_000_000) })

        /// `last` has what the last run of the app has left.
        init(isOn: Bool = true, isConnected: Bool = true, name: String? = "Anna", after last: Bench? = nil) throws {
            scratch = try last?.scratch ?? ScratchSettings()
            choices = PhoneChoices(scratch.defaults)
            if choices.isOn != isOn { choices.isOn = isOn }
            keeper = FakeKeeping(isConnected ? KeptLink(secret: .made("k"), name: name) : nil)
            desk.start(hub)
        }

        func isReady() async -> Bool { await eventually { desk.connection.secret != nil && desk.isResting } }

        func waits(_ name: String = "a", _ agent: PhoneFact.Agent = .claude, since began: Double? = nil, titled title: String? = "Checkout tests") -> Happening {
            Happening("waiting \(name)", time: began.map { .began($0) }, .waiting, .orange, spoken: Spoken(.needed, of: name) { nil }, phone: PhoneFact(agent, .waits(nil), in: "/work/shop", titled: title))
        }

        func tell(_ all: Happening..., card: Attention? = nil, isNew: Bool = true) {
            hub.audience.forEach { $0.hear(HubNews(new: isNew ? all : [], signal: HubSignal(title: "Hub", happenings: all, attention: card), isSeen: false)) }
        }

        /// Something waits while the user is away, and becomes due.
        func due(_ what: Happening? = nil) async -> Bool {
            presence.isLocked = true
            tell(what ?? waits())
            guard await eventually({ clock.sleeping == 1 }) else { return false }
            clock.advance(by: .seconds(30))
            return await eventually { desk.isResting }
        }
    }

    // MARK: Choices

    @Test func beginsWithTheUsualAndRemembers() throws {
        let scratch = try ScratchSettings(), first = Preferences(scratch.defaults).phone
        #expect(!first.isOn && first.whenNeeded && first.whenStopped && first.whenCode && first.whenStart && !first.sendsSessions && !first.sendsNames && !first.sendsQuestions && first.taken == nil && first.isUntouched)
        (first.whenCode, first.whenStart) = (false, false)
        (first.isOn, first.whenNeeded, first.whenStopped, first.sendsSessions, first.sendsNames, first.sendsQuestions, first.taken) = (true, false, false, true, true, true, Date(timeIntervalSince1970: 7))
        let all = Preferences(scratch.defaults), second = all.phone
        #expect(second.isOn && !second.whenNeeded && !second.whenStopped && !second.whenCode && !second.whenStart && second.sendsSessions && second.sendsNames && second.sendsQuestions && second.taken == Date(timeIntervalSince1970: 7) && !second.isUntouched && !all.isUntouched)
        for key in ["phoneIsOn", "phoneWhenNeeded", "phoneWhenStopped", "phoneWhenCode", "phoneWhenStart", "phoneSendsSessions", "phoneSendsNames", "phoneSendsQuestions", "phoneTaken", "phoneTold"] { scratch.defaults.set(["sideways"], forKey: key) }
        let third = PhoneChoices(scratch.defaults)
        #expect(!third.isOn && third.whenNeeded && third.whenStopped && third.whenCode && third.whenStart && !third.sendsSessions && !third.sendsNames && !third.sendsQuestions && third.taken == nil && third.told.isEmpty)
    }

    @Test func whoSendsNamesOfProjectsHasNotChosenThoseOfSessions() throws {
        let scratch = try ScratchSettings()
        scratch.defaults.set(true, forKey: "phoneSendsNames")
        let choices = PhoneChoices(scratch.defaults)
        #expect(choices.sendsNames && !choices.sendsSessions)
        (choices.sendsNames, choices.sendsSessions) = (false, true)
        let next = PhoneChoices(scratch.defaults)
        #expect(!next.sendsNames && next.sendsSessions)
    }

    @Test(arguments: [true, false]) func whatIsToldOfCodeAndOfStartsIsRememberedApart(ofCode: Bool) throws {
        let scratch = try ScratchSettings(), choices = PhoneChoices(scratch.defaults)
        if ofCode { choices.whenCode = false } else { choices.whenStart = false }
        let next = PhoneChoices(scratch.defaults)
        #expect(next.whenCode == !ofCode && next.whenStart == ofCode && next.whenNeeded && next.whenStopped)
    }

    @Test func eachKindHasItsSwitch() throws {
        let scratch = try ScratchSettings(), choices = PhoneChoices(scratch.defaults)
        let facts: [PhoneFact] = [PhoneFact(.claude, .waits(.plan)), PhoneFact(.claude, .failed(nil)), .build(in: nil), .review(in: nil), .start(of: .claude, in: nil), PhoneFact(.claude, .test)]
        func wanted() -> [Bool] { facts.map(choices.wants) }
        #expect(wanted() == [true, true, true, true, true, true])
        choices.whenNeeded = false
        #expect(wanted() == [false, true, true, true, true, true])
        (choices.whenNeeded, choices.whenStopped) = (true, false)
        #expect(wanted() == [true, false, true, true, true, true])
        (choices.whenStopped, choices.whenCode) = (true, false)
        #expect(wanted() == [true, true, false, false, true, true])
        (choices.whenCode, choices.whenStart) = (true, false)
        #expect(wanted() == [true, true, true, true, false, true])
    }

    // MARK: On and off

    /// Then GitHub and GitLab are asked with the display off too.
    @Test func itTellsOfCodeOnlyWhileItIsOnAndThatIsWanted() throws {
        #expect(try !Bench(isOn: false).desk.tellsOfCode)
        let bench = try Bench()
        #expect(bench.desk.tellsOfCode)
        bench.choices.whenCode = false
        #expect(!bench.desk.tellsOfCode)
        bench.choices.whenCode = true
        bench.desk.turn(on: false)
        #expect(!bench.desk.tellsOfCode)
    }

    @Test func offNobodyIsAskedAndNobodyIsTold() async throws {
        let bench = try Bench(isOn: false)
        for _ in 0..<50 { await Task.yield() }
        #expect(bench.hub.audience.isEmpty && bench.presence.onLock == nil && bench.keeper.reads == 0 && bench.line.asked == [] && bench.desk.connection.state == .unknown && bench.desk.isResting)
    }

    @Test func onItTellsOnceAndSaysWhen() async throws {
        let bench = try Bench()
        #expect(bench.hub.audience.count == 1 && bench.presence.onLock != nil, "before the file is read, or something would be lost")
        #expect(await bench.isReady())
        #expect(await bench.due())
        #expect(bench.line.asked == [.send(PhoneFact(.claude, .waits(nil)), 0, .made("k"))], "without a name")
        #expect(bench.choices.taken == Date(timeIntervalSince1970: 1_800_000_000) && bench.desk.sender.failure == nil)
        bench.choices.sendsNames = true
        bench.tell()
        bench.clock.advance(by: .seconds(600)) // the same session is not told of again sooner
        #expect(await bench.due())
        #expect(bench.line.sent.last?.project?.words == "shop" && bench.line.sent.last?.session == nil)
        (bench.choices.sendsNames, bench.choices.sendsSessions) = (false, true)
        bench.tell()
        bench.clock.advance(by: .seconds(600))
        #expect(await bench.due())
        #expect(bench.line.sent.count == 3 && bench.line.sent.last?.session?.words == "Checkout tests" && bench.line.sent.last?.project == nil)
    }

    @Test func aQuestionGoesOnlyWhereThatIsWanted() async throws {
        let bench = try Bench()
        #expect(await bench.isReady())
        func asks(_ began: Double) -> Happening { Happening("asks", time: .began(began), .waiting, .orange, phone: PhoneFact(.claude, .waits(.question), titled: "Checkout tests", asking: "Which?")) }
        #expect(await bench.due(asks(1)))
        #expect(bench.line.sent.last?.thing == .agent(.claude, .waits(.question)) && bench.line.sent.last?.asked == nil && bench.line.sent.last?.session == nil)
        bench.choices.sendsQuestions = true
        bench.tell()
        bench.clock.advance(by: .seconds(600))
        #expect(await bench.due(asks(1000)))
        #expect(bench.line.sent.count == 2 && bench.line.sent.last?.asked?.words == "Which?" && bench.line.sent.last?.session == nil)
    }

    /// By the time at which it was asked for, all the way from the hub to the line.
    @Test func aReviewThatIsAskedForAgainIsToldAgain() async throws {
        let bench = try Bench()
        #expect(await bench.isReady())
        func review(_ began: Double) -> Happening { Happening("review", time: .began(began), .news, .purple, phone: .review(in: "acme/shop")) }
        #expect(await bench.due(review(1000)))
        bench.tell()
        bench.clock.advance(by: .seconds(7200))
        #expect(await bench.due(review(1000)) && bench.line.sent.count == 1)
        bench.tell()
        #expect(await bench.due(review(8000)) && bench.line.sent == [.review(in: nil), .review(in: nil)])
    }

    @Test func turnedOffNothingIsObserved() async throws {
        let bench = try Bench()
        #expect(await bench.isReady())
        bench.presence.isLocked = true
        bench.tell(bench.waits())
        #expect(await eventually { bench.clock.sleeping == 1 })
        bench.desk.turn(on: false)
        #expect(await eventually { bench.desk.isResting && bench.clock.sleeping == 0 } && bench.hub.audience.isEmpty && bench.presence.onLock == nil && !bench.choices.isOn)
        #expect(bench.desk.connection.state == .connected(name: "Anna") && bench.line.asked == [], "the chat stays connected")
        bench.desk.turn(on: true)
        bench.desk.turn(on: true)
        #expect(bench.hub.audience.count == 1 && bench.presence.onLock != nil)
    }

    /// Until the user turns it off and on again: then it begins anew.
    @Test func aWaitIsToldOnceHoweverOftenTheAppIsStarted() async throws {
        let first = try Bench(), waits = first.waits(since: 1_000)
        #expect(await first.isReady())
        #expect(await first.due(waits) && first.line.sent.count == 1 && !first.choices.told.isEmpty)
        let second = try Bench(after: first)
        #expect(await second.isReady() && second.choices.told == first.choices.told && !second.choices.told.isEmpty)
        second.presence.isLocked = true
        second.tell(waits, second.waits("b", since: 1_000), isNew: false)
        #expect(await eventually { second.clock.sleeping == 1 })
        second.clock.advance(by: .seconds(30))
        #expect(await eventually { second.desk.isResting } && second.line.asked == [.send(PhoneFact(.claude, .waits(nil)), 0, .made("k"))] && second.choices.told != first.choices.told)
        second.desk.turn(on: false)
        #expect(second.choices.told.isEmpty && second.scratch.defaults.object(forKey: "phoneTold") == nil)
        second.desk.turn(on: true)
        #expect(await second.due(waits) && second.line.sent.count == 2)
    }

    /// 0 is what an agent's file gives that does not tell the time. All of these would be one wait.
    @Test(arguments: [nil, 0] as [Double?]) func aWaitWithoutATimeIsToldEachTime(began: Double?) async throws {
        let bench = try Bench()
        #expect(await bench.isReady())
        for count in 1...2 {
            #expect(await bench.due(bench.waits(since: began)) && bench.line.sent.count == count)
            bench.tell()
            bench.clock.advance(by: .seconds(600))
        }
    }

    /// The lock tells that somebody was there in between, and only then the Mac is asked for it.
    @Test func whatStopsAgainIsToldOnceSomebodyHasComeAndGone() async throws {
        let bench = try Bench()
        #expect(await bench.isReady())
        func stops(at moment: Double) -> Happening { Happening("stopped a", time: .began(moment), .failure, .red, phone: PhoneFact(.claude, .failed(.limit))) }
        bench.presence.idle = .seconds(1000)
        bench.presence.lock()
        #expect(bench.presence.asked == 0)
        #expect(await bench.due(stops(at: 1_000)) && bench.line.sent.count == 1)
        bench.clock.advance(by: .seconds(600))
        #expect(await bench.due(stops(at: 2_000)) && bench.line.sent.count == 1)
        bench.presence.idle = .seconds(3)
        bench.presence.lock()
        bench.presence.idle = .seconds(1000)
        #expect(await bench.due(stops(at: 3_000)) && bench.line.sent.count == 2)
    }

    @Test func withoutAConnectionItTurnsItselfOff() async throws {
        let bench = try Bench(isConnected: false)
        #expect(await eventually { bench.desk.connection.state == .none } && bench.desk.connection.trouble == .forgotten)
        #expect(!bench.choices.isOn && bench.hub.audience.isEmpty && bench.presence.onLock == nil && bench.desk.isResting)
    }

    @Test func connectedItIsOnAndDisconnectedOff() async throws {
        let bench = try Bench(isOn: false, isConnected: false)
        bench.choices.taken = .distantPast
        await bench.desk.look()
        bench.desk.connection.connect()
        #expect(await eventually { bench.pace.sleeping == 1 } && bench.hub.audience.isEmpty)
        bench.line.state = .success(.connected(name: "Anna"))
        bench.pace.advance(by: .seconds(3))
        #expect(await eventually { bench.choices.isOn } && bench.hub.audience.count == 1 && bench.presence.onLock != nil && bench.choices.taken == nil)
        bench.desk.sender.sendTest()
        #expect(await eventually { bench.choices.taken != nil })
        bench.desk.connection.disconnect()
        #expect(!bench.choices.isOn && bench.hub.audience.isEmpty && bench.presence.onLock == nil && bench.choices.taken == nil)
        bench.desk.sender.sendTest()
        #expect(await eventually { !bench.desk.sender.isTesting } && bench.line.sent.count == 1)
    }

    /// At the start of the app something may be due before the file is read, and the settings may be opened without anything being chosen.
    @Test func whatIsNotKnownYetIsFoundOut() async throws {
        let bench = try Bench(isOn: false)
        await bench.desk.sender.send(PhoneMessage(PhoneFact(.claude, .waits(nil)), and: Array(repeating: PhoneFact(.codex, .waits(nil)), count: 3)))
        #expect(bench.line.asked == [.send(PhoneFact(.claude, .waits(nil)), 3, .made("k"))] && bench.keeper.reads == 1)
        let fresh = try Bench(isOn: false, isConnected: false)
        fresh.scratch.defaults.removeObject(forKey: "phoneIsOn")
        await fresh.desk.look()
        #expect(fresh.desk.connection.trouble == nil && PhoneChoices(fresh.scratch.defaults).isUntouched)
    }

    /// The settings are closed while nobody has taken the link yet.
    @Test func leavingTheSettingsGivesTheLinkUp() async throws {
        let bench = try Bench(isOn: false, isConnected: false)
        await bench.desk.look()
        bench.desk.connection.connect()
        #expect(await eventually { bench.pace.sleeping == 1 })
        bench.desk.leave()
        #expect(await eventually { bench.desk.connection.state == .none && bench.line.removed == [.made("a")] && bench.pace.sleeping == 0 } && !bench.choices.isOn)
    }

    @Test func aKindThatIsSwitchedOnIsTold() async throws {
        let bench = try Bench()
        #expect(await bench.isReady())
        (bench.choices.whenNeeded, bench.presence.isLocked) = (false, true)
        bench.tell(bench.waits())
        #expect(await eventually { bench.desk.isResting } && bench.clock.sleeping == 0)
        bench.choices.whenNeeded = true
        bench.desk.chosen()
        #expect(await eventually { bench.clock.sleeping == 1 })
        bench.desk.turn(on: false)
    }

    // MARK: What becomes of a message

    @Test(arguments: [.soon, .day, .busy, .unreachable, .refused] as [PhoneFailure]) func aFailureIsToldAndNothingIsTriedAgain(failure: PhoneFailure) async throws {
        let bench = try Bench()
        #expect(await bench.isReady())
        bench.line.failsToSend = failure
        #expect(await bench.due())
        #expect(bench.desk.sender.failure == failure && bench.choices.taken == nil && bench.desk.connection.secret == .made("k") && bench.choices.isOn)
        bench.clock.advance(by: .seconds(3600))
        for _ in 0..<50 { await Task.yield() }
        #expect(bench.line.sent.count == 1 && bench.clock.sleeping == 0)
        bench.line.failsToSend = nil
        bench.desk.sender.sendTest()
        #expect(await eventually { bench.desk.sender.failure == nil && bench.choices.taken != nil })
    }

    @Test(arguments: [(.notLinked, .stopped), (.blocked, .blocked)] as [(PhoneFailure, PhoneConnection.Trouble)])
    func whatWasEndedInTheChatIsOverHere(failure: PhoneFailure, trouble: PhoneConnection.Trouble) async throws {
        let bench = try Bench()
        #expect(await bench.isReady())
        bench.line.failsToSend = failure
        #expect(await bench.due())
        #expect(bench.desk.connection.state == .none && bench.desk.connection.trouble == trouble && bench.desk.sender.failure == nil)
        #expect(!bench.choices.isOn && bench.hub.audience.isEmpty && bench.presence.onLock == nil)
        #expect(await eventually { bench.keeper.kept == nil } && bench.line.removed == [])
    }

    /// The answer about a chat that the user has left meanwhile says nothing of another.
    @Test func anAnswerThatComesTooLateChangesNothing() async throws {
        let bench = try Bench()
        #expect(await bench.isReady())
        (bench.line.isHeld, bench.line.failsToSend) = (true, .notLinked)
        bench.desk.sender.sendTest()
        bench.desk.sender.sendTest()
        #expect(await eventually { bench.line.isAwaited } && bench.desk.sender.isTesting)
        bench.desk.connection.disconnect()
        bench.line.letGo()
        #expect(await eventually { !bench.desk.sender.isTesting } && bench.desk.connection.trouble == nil && bench.desk.sender.failure == nil)
        #expect(bench.line.sent == [PhoneFact(.claude, .test)], "pressed twice it is one")
    }

    // MARK: From the hub

    @Test func aCardAndItsSessionAreOneAndAllElseIsNothing() async throws {
        let bench = try Bench()
        #expect(await bench.isReady())
        bench.presence.isLocked = true
        let card = Attention(id: UUID(), title: "T", announcement: "A", spoken: Spoken(.needed, of: "a") { nil }, phone: PhoneFact(.claude, .waits(.command)))
        bench.tell(bench.waits(), Happening("done", .news, .green, spoken: Spoken(.done) { nil }), card: card)
        #expect(await eventually { bench.clock.sleeping == 1 })
        bench.hub.audience.forEach { $0.opened(); $0.clicked() }
        bench.clock.advance(by: .seconds(30))
        #expect(await eventually { bench.desk.isResting } && bench.line.asked == [.send(PhoneFact(.claude, .waits(.command)), 0, .made("k"))])
        // Without a subject a thing is known by itself.
        let (x, y) = (Attention(id: UUID(), title: "T", announcement: "A", phone: PhoneFact(.codex, .waits(.plan))), Happening("other", .waiting, .orange, phone: PhoneFact(.claude, .waits(nil))))
        bench.clock.advance(by: .seconds(60))
        bench.tell(y, card: x)
        #expect(await eventually { bench.clock.sleeping == 1 })
        bench.clock.advance(by: .seconds(30))
        #expect(await eventually { bench.desk.isResting } && bench.line.asked.last == .send(PhoneFact(.codex, .waits(.plan)), 1, .made("k")))
        bench.tell(Happening("build", .failure, .red), card: Attention(id: UUID(), title: "T", announcement: "A"))
        #expect(await eventually { bench.desk.isResting } && bench.clock.sleeping == 0)
    }

    /// A build has no subject: it is known by what has happened. A start is one thing on its card and in the list.
    @Test func aBuildAReviewAndAStartAreToldOfInOrder() async throws {
        let bench = try Bench()
        bench.choices.sendsNames = true
        #expect(await bench.isReady())
        bench.presence.isLocked = true
        let build = Happening("code build", time: .moved(7), .failure, .red, spoken: Spoken(.failed) { nil }, phone: .build(in: "acme/rocket")), review = Happening("code review", time: .began(7), .news, .purple, phone: .review(in: "acme/moon"))
        let start = PhoneFact.start(of: .codex, in: "/work/shop")
        bench.tell(review, build, Happening("start 1", .waiting, .orange, spoken: Spoken(.needed, of: "start 1") { nil }, phone: start), card: Attention(id: UUID(), title: "T", announcement: "A", spoken: Spoken(.needed, of: "start 1") { nil }, phone: start))
        #expect(await eventually { bench.clock.sleeping == 1 })
        bench.clock.advance(by: .seconds(30))
        #expect(await eventually { bench.desk.isResting } && bench.line.messages == [PhoneMessage(start, and: [.review(in: nil), .build(in: nil)])] && bench.line.sent[0].project?.words == "shop")
    }

    /// The whole way, from a list of sessions to what is sent, with the real hub on a display that is not there, and the voice's place taken by another.
    @Test func aSessionThatWaitsIsToldThroughTheRealHub() async throws {
        final class Other: HubAudience {
            var news = 0
            func hear(_ news: HubNews) { self.news += 1 }
            func opened() {}
            func clicked() {}
        }
        let bench = try Bench(), other = Other(), changes = ModuleChanges(), broker = RequestBroker()
        let sessions = AgentsStore { changes.tell() }, requests = RequestStore(broker: broker) { changes.tell() }
        let hub = ModuleHub([.agents(sessions: sessions, requests: requests, changes: changes, isAnsweringOff: false, open: { _ in true }, run: {})])
        let screen = Screen(id: 1, frame: CGRect(x: -20000, y: -20000, width: 1512, height: 982), camera: .notch(CGRect(x: -19336.5, y: -19050, width: 185, height: 32)))
        let shell = NotchShell(signal: hub.signal, surroundings: Surroundings(screens: { [screen] }, pointer: { .zero }, announce: { _ in }), onClose: {}) { _, _ in Text("page") }
        let answering = Task { await requests.follow() }
        defer {
            answering.cancel()
            shell.surfaces.values.forEach { $0.remove() }
        }
        shell.arrange()
        shell.join(other)
        bench.desk.start(shell)
        bench.desk.turn(on: false) // it listened to the other hub
        bench.desk.turn(on: true)
        hub.start { [shell] in shell.show($0) }
        #expect(await bench.isReady() && shell.audience.count == 2)
        bench.presence.isLocked = true
        func tell(_ activity: Session.Activity, since: Double, name: String = "Secret title") async {
            await sessions.follow(ListSource(lists: [[Session(id: .init(source: .test, value: "s"), name: name, folder: URL(filePath: "/work/shop"), activity: activity, since: Date(timeIntervalSince1970: since), processID: 1)]]))
        }
        await tell(.waiting, since: 1)
        #expect(await eventually { bench.clock.sleeping == 1 })
        await broker.admit(IncomingRequest(id: RequestID(), request: PermissionRequest(source: .test, sessionID: "s", folder: "/work/shop", tool: "Edit", parts: []), reply: FakeReply()))
        #expect(await eventually { hub.signal.attention?.phone?.thing == .agent(.claude, .waits(.edit)) })
        bench.clock.advance(by: .seconds(30))
        #expect(await eventually { bench.desk.isResting } && bench.line.asked == [.send(PhoneFact(.claude, .waits(.edit)), 0, .made("k"))])
        #expect(other.news >= 3, "who listened before hears on")
        bench.choices.sendsSessions = true
        await tell(.waiting, since: 1, name: "Another title")
        #expect(await eventually { hub.signal.attention?.phone?.session?.words == "Another title" } && bench.desk.isResting && bench.line.sent.count == 1, "the same wait under another name")
        bench.clock.advance(by: .seconds(600))
        await tell(.waiting, since: 1000, name: "shop")
        #expect(await eventually { bench.clock.sleeping == 1 })
        await tell(.waiting, since: 1000, name: "Checkout tests")
        #expect(await eventually { hub.signal.attention?.phone?.session?.words == "Checkout tests" })
        bench.clock.advance(by: .seconds(30))
        #expect(await eventually { bench.desk.isResting } && bench.line.sent.count == 2 && bench.line.sent.last?.session?.words == "Checkout tests", "the name it has when it is told")
    }

    // MARK: The settings

    @Test func eachStateHasItsWords() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let now = Date(timeIntervalSince1970: 1_800_000_000), english = Locale(identifier: "en_GB") // 15 January 2027, 08:00
        func face(_ failure: PhoneFailure? = nil, _ taken: Date? = nil, isTesting: Bool = false) -> PhoneFace { PhoneFace(isTesting: isTesting, failure, taken: taken, at: now, calendar: calendar, locale: english) }
        #expect(face().words == "No notifications sent yet." && face().light == .off && face(.day, now, isTesting: true).light == .underWay)
        #expect(face(nil, now - 3600).words == "Last taken by Telegram at 7:00." && face(nil, now - 3600).light == .good)
        #expect(face(nil, now - 86_400).words == "Last taken by Telegram on 14 Jan 2027 at 8:00.", "\(face(nil, now - 86_400).words)")
        let failures = [PhoneFailure.unreachable, .day, .busy, .soon, .refused].map { face($0, now) }
        #expect(Set(failures.map(\.words)).count == 5 && failures.allSatisfy { $0.light == .attention })
        let troubles = PhoneConnection.Trouble.allCases.map { PhoneFace($0) }
        #expect(Set(troubles.map(\.words)).count == troubles.count)
        for words in (failures + troubles + [face(), face(nil, now)]).map(\.words) { #expect(!words.contains("delivered") && !words.lowercased().contains("message") && words.hasSuffix("."), "\(words)") }
    }

    /// In a copy that was built without an address there is no such tab.
    @Test(arguments: [("", false), ("<key>NotchPhoneRelay</key><string></string>", false), ("<key>NotchPhoneRelay</key><string>http://phone.example.com</string>", false), ("<key>NotchPhoneRelay</key><string>https://phone.example.com</string>", true)])
    func withoutAnAddressThereIsNothing(fact: String, isThere: Bool) throws {
        let scratch = try ScratchSettings(), folder = try ScratchFolder(), app = folder.file("Hub.app")
        try FileManager.default.createDirectory(at: app.appending(path: "Contents"), withIntermediateDirectories: true)
        try Data("<plist><dict>\(fact)</dict></plist>".utf8).write(to: app.appending(path: "Contents/Info.plist"))
        #expect((PhoneDesk(PhoneChoices(scratch.defaults), in: try #require(Bundle(url: app))) != nil) == isThere)
    }

    /// The square is a picture of the link, and of nothing else.
    @Test func thePictureSaysTheLink() async throws {
        let picture = try #require(await LinkPicture.make(of: FakeLine.link))
        let large = try #require(CIFilter(name: "CILanczosScaleTransform", parameters: [kCIInputImageKey: CIImage(cgImage: picture), kCIInputScaleKey: 8])?.outputImage)
        let found = CIDetector(ofType: CIDetectorTypeQRCode, context: CIContext(options: [.useSoftwareRenderer: true]))?.features(in: large) as? [CIQRCodeFeature]
        #expect(found?.map(\.messageString) == [FakeLine.link.absoluteString])
    }

    private func window(_ bench: Bench) throws -> NSWindow {
        let settings = SettingsWindow([.phone(bench.desk)], onLook: {}, leave: {})
        settings.prepare()
        return try #require(settings.window)
    }

    private func press(_ title: String, in window: NSWindow) async {
        #expect(await eventually { AccessibleTree(window).button(title) != nil }, "\(title)")
        _ = AccessibleTree(window).button(title)?.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
    }

    /// Each button does what it says.
    @Test func theTabLeadsThroughAllOfIt() async throws {
        let bench = try Bench(isOn: false, isConnected: false), window = try window(bench)
        await press("Connect Telegram", in: window)
        #expect(await eventually { bench.pace.sleeping == 1 })
        await press("Cancel", in: window)
        #expect(await eventually { bench.line.removed.count == 1 })
        await press("Connect Telegram", in: window)
        #expect(await eventually { bench.pace.sleeping == 1 })
        bench.line.state = .success(.connected(name: "Anna"))
        bench.pace.advance(by: .seconds(3))
        await press("Send Test Notification", in: window)
        #expect(await eventually { bench.line.sent == [PhoneFact(.claude, .test)] })
        await press("Disconnect", in: window)
        #expect(await eventually { bench.desk.connection.state == .none && bench.keeper.kept == nil })
    }

    enum Kind: String, CaseIterable { case none, unreachable, offered, connected, strangeName, off, failed, stopped }

    /// Pictures to look at, where asked for: `NOTCH_PICTURES=<folder>`.
    @Test(arguments: Kind.allCases, [NSAppearance.Name.aqua, .darkAqua])
    func theTabFitsItsWindow(kind: Kind, look: NSAppearance.Name) async throws {
        let isConnected = ![.none, .unreachable, .offered].contains(kind)
        let bench = try Bench(isOn: isConnected && kind != .off, isConnected: isConnected, name: kind == .strangeName ? "Anna\u{202E}\n" + String(repeating: "very", count: 14) : "Anna")
        await bench.desk.look()
        switch kind {
        case .none, .strangeName, .off: break
        case .unreachable:
            bench.line.failsToOffer = .unreachable
            bench.desk.connection.connect()
            #expect(await eventually { bench.desk.connection.trouble != nil })
        case .offered:
            bench.desk.connection.connect()
            #expect(await eventually { bench.pace.sleeping == 1 })
        case .connected: bench.choices.taken = .now
        case .failed, .stopped:
            bench.line.failsToSend = kind == .failed ? .unreachable : .notLinked
            bench.desk.sender.sendTest()
            #expect(await eventually { !bench.desk.sender.isTesting })
        }
        let window = try window(bench), view = try #require(window.contentView?.superview)
        window.appearance = NSAppearance(named: look)
        // On a busy Mac it takes a while until it is drawn.
        #expect(await eventually { AccessibleTree(window).words.contains { $0.contains("without end-to-end encryption") } && window.contentLayoutRect.height > 80 })
        if ProcessInfo.processInfo.environment["NOTCH_PICTURES"] != nil { try await Task.sleep(for: .milliseconds(400)) } // for all that moves
        let words = AccessibleTree(window).words, isStillConnected = isConnected && kind != .stopped
        #expect(window.title == "Notifications" && window.contentLayoutRect.height > 80 && window.contentLayoutRect.height < 720)
        func says(_ text: String) -> Bool { words.contains { $0.contains(text) } }
        #expect(says("without end-to-end encryption") && says("asleep sends nothing"))
        #expect(says("Connect Telegram") == (!isStillConnected && kind != .offered) && says("Press Start in Telegram") == (kind == .offered) && says("QR code") == (kind == .offered))
        #expect(says("Disconnect") == (isStillConnected || kind == .stopped) && says("Send Names of Projects") == (isStillConnected && kind != .off) && says("Send Names of Sessions") == (isStillConnected && kind != .off)
            && says("When a Build Fails or a Review Is Asked For") == (isStillConnected && kind != .off) && says("When envai Stops a Start") == (isStillConnected && kind != .off) && says("Connected to Anna") == isStillConnected)
        #expect(!words.contains { $0.contains("\u{202E}") || $0.contains("Messages") })
        guard let folder = ProcessInfo.processInfo.environment["NOTCH_PICTURES"] else { return }
        let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: picture)
        try picture.representation(using: .png, properties: [:])?.write(to: URL(filePath: folder).appending(path: "notifications-\(kind)-\(look == .aqua ? "light" : "dark").png"))
    }
}
