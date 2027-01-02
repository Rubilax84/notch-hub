@testable import AgentsFeature
import AppKit
import Core
@testable import HubKit
import HubStyle
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

/// A session whose turn ended by an error: it does not look as if it were done.
@MainActor @Suite(.serialized, .timeLimit(.minutes(1)))
struct StoppedTests {
    private let stage = CardStage()
    private var store: AgentsStore { stage.desk.sessions }
    private static let began = Date.now - 310

    private func session(_ name: String, _ activity: Session.Activity, ago: Double = 0) -> Session {
        Session(id: SessionID(source: .test, value: name), name: name, folder: URL(filePath: "/work/shop"), activity: activity, since: Self.began - ago, processID: 1)
    }

    private func row(_ name: String, _ cause: StopCause, ago: Double = 0, isNews: Bool = true) -> SessionRow { SessionRow(session: session(name, .idle, ago: ago), stoppedBy: cause, isNews: isNews) }

    /// All of them worked, and those in `stopped` were stopped.
    private func play(stopped: [(String, StopCause)], done: [String] = [], beside others: [Session] = []) async {
        let names = stopped.map(\.0) + done, ended = names.enumerated().map { session($1, .idle, ago: Double($0)) }, stops = TurnStops(), stream = stops.stream()
        await store.follow(ListSource(lists: [names.map { session($0, .working, ago: 1000) } + others, ended + others]))
        for ((_, cause), session) in zip(stopped, ended) { stops.tell(TurnStop(session: session.id, moment: session.since, cause: cause)) }
        _ = stops.stream() // ends the first
        await store.follow(stream)
    }

    // MARK: Words

    @Test func eachCauseHasOurOwnWordsOrNone() {
        #expect(StopCause.allCases.map { row("a", $0).reason } == ["Limit reached", "Billing", "Sign in again", "It was interrupted", nil])
        #expect(SessionRow(session: session("a", .idle), isFinished: true).reason == nil && SessionRow(session: session("a", .working), stoppedBy: .billing).reason == nil)
        let stopped = row("a", .billing), locale = Locale(identifier: "en_US")
        #expect(stopped.status == .stopped && stopped.state(at: Self.began + 310, locale: locale) == "Stopped" && stopped.time(at: Self.began + 310, locale: locale) == "5 min. ago")
    }

    @Test func whenItCanGoOnStandsInPlaceOfWhenItStopped() {
        let now = Self.began + 310, zone = TimeZone.gmt, locale = Locale(identifier: "en_GB"), ends = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 86400).rounded(.up) * 86400 + 6 * 86400 + 8 * 3600)
        let known = SessionRow(session: session("a", .idle), finished: FinishedTurn(ended: Self.began, isNews: true, cause: .tooManyRequests), limitEnds: ends)
        #expect(known.details(at: ends - 3600, locale: locale, timeZone: zone) == ["Limit resets 08:00"])
        #expect(row("a", .tooManyRequests).details(at: now, locale: locale, timeZone: zone) == ["Limit reached", "5 min ago"])
        #expect(SessionRow(session: session("a", .idle), isFinished: true).details(at: now, locale: locale, timeZone: zone) == ["5 min ago"])
    }

    @Test func onlyWhatALimitStoppedAsksForItsEnd() async {
        var asked: [String] = []
        let ends = Date.now + 3600, store = AgentsStore(limitEnds: { asked.append($0.name); return ends }) {}, stops = TurnStops(), stream = stops.stream()
        let names = ["limit", "bill", "done"]
        await store.follow(ListSource(lists: [names.map { session($0, .working, ago: 1000) }, names.map { session($0, .idle) }]))
        for (name, cause) in [("limit", StopCause.tooManyRequests), ("bill", .billing)] { stops.tell(TurnStop(session: session(name, .idle).id, moment: Self.began, cause: cause)) }
        _ = stops.stream() // ends the first
        await store.follow(stream)
        asked = []
        #expect(Dictionary(uniqueKeysWithValues: store.rows.map { ($0.session.name, $0.limitEnds) }) == ["limit": ends, "bill": nil, "done": nil] && asked == ["limit"])
    }

    // MARK: The closed notch

    @Test func theNotchNamesItInRedAndGlowsUntilItIsSeen() async {
        await play(stopped: [("Checkout", .other)], done: ["Landing"], beside: [session("Works", .working)])
        let module = stage.desk.module(), glance = module.glance()
        #expect(glance?.note?.title == "Checkout" && glance?.note?.state == "Stopped" && glance?.note?.color == Palette.rose && glance?.note?.stays == false)
        #expect(glance?.urgency == .warning && glance?.words == "1 stopped" && glance?.label == "1 session stopped", "it goes before what works")
        #expect(module.happenings().map(\.weight) == [.failure, .news] && module.happenings().first?.color == Palette.red)
        #expect(HubSignal(title: "", happenings: module.happenings()).lasting == module.happenings().first)
        #expect(ModuleContract.breaches(of: module).isEmpty && module.openNote(glance!.note!.id))
        store.markSeen()
        #expect(module.happenings().isEmpty && module.glance()?.words == "1 working" && module.glance()?.note == nil)
        #expect(store.rows.map(\.status) == [.working, .stopped, .finished], "the rows stay")
    }

    @Test func whoWaitsGoesBeforeItAndItBeforeWhatIsDone() {
        let waits = SessionRow(session: session("Asks", .waiting), isFinished: false), stopped = row("Checkout", .other, ago: 60)
        #expect(Glance(rows: [waits, stopped])?.note?.title == "Asks" && Glance(rows: [waits, stopped])?.urgency == .waiting)
        let done = SessionRow(session: session("Landing", .idle), isFinished: true)
        #expect(Glance(rows: [row("Seen", .other, isNews: false), done])?.note?.state == "Done")
        #expect(stopped.noteID != done.noteID && row("a", .other).noteID != SessionRow(session: session("a", .idle), isFinished: true).noteID, "it is told anew where it was taken for done")
    }

    @Test func theyStandBeforeWhatIsDone() async {
        await play(stopped: [("Newest", .other), ("Older", .billing)], done: ["Done"], beside: [session("Runs", .background, ago: 9000)])
        await store.follow(ListSource(lists: [[session("Newest", .idle), session("Older", .idle, ago: 1), session("Done", .idle, ago: -60), session("Runs", .background, ago: 9000)]]))
        #expect(store.rows.map(\.session.name) == ["Runs", "Newest", "Older", "Done"])
    }

    @Test func everyWordTellsTheShell() async {
        var changes = 0
        let store = AgentsStore { changes += 1 }, stops = TurnStops(), stream = stops.stream()
        await store.follow(ListSource(lists: [[session("a", .working, ago: 9)], [session("a", .idle)]]))
        changes = 0
        stops.tell(TurnStop(session: session("a", .idle).id, moment: Self.began, cause: .other))
        _ = stops.stream()
        await store.follow(stream)
        #expect(changes == 1)
    }

    /// The user has broken it off: no news, nothing in the notch, and no row while those at rest are not shown.
    @Test func whatTheUserBrokeOffOnlyRests() async {
        let stops = TurnStops(), stream = stops.stream(), ended = session("Checkout", .idle)
        await store.follow(ListSource(lists: [[session("Checkout", .working, ago: 1000)], [ended]]))
        let module = stage.desk.module()
        #expect(module.happenings().count == 1, "as far as anybody knows")
        stops.tell(TurnStop(session: ended.id, moment: ended.since, cause: .interrupted, isByUser: true))
        _ = stops.stream() // ends the first
        await store.follow(stream)
        #expect(module.happenings().isEmpty && module.glance() == nil && store.rows.isEmpty && store.resting.map(\.status) == [.idle])
    }

    @Test func whatSomethingElseBrokeOffLooksLikeEachThatWasStopped() async {
        await play(stopped: [("Checkout", .interrupted)])
        let happening = stage.desk.module().happenings().first
        #expect(happening?.weight == .failure && happening?.color == Palette.red && happening?.spoken != nil && happening?.phone == nil)
        #expect(store.rows.first?.status == .stopped && stage.desk.module().glance()?.words == "1 stopped")
    }

    // MARK: In the hub

    @Test func theButtonSaysWhatItTakesAway() {
        let stopped = row("a", .other), done = SessionRow(session: session("b", .idle), isFinished: true), works = SessionRow(session: session("c", .working), isFinished: false)
        #expect([[], [stopped], [done]].map(ClearResultsButton.title) == [nil, nil, nil], "for one its cross is enough")
        #expect([[stopped, stopped], [done, done], [stopped, done]].map(ClearResultsButton.title) == ["Clear Stopped", "Clear Done", "Clear Stopped and Done"])
        #expect(ClearResultsButton.results(in: [works, stopped, done]) == [stopped, done])
        #expect(ClearResultsButton([stopped]) {} == nil && ClearResultsButton([stopped, done]) {} != nil)
    }

    private func elements(_ start: String, in panel: NSPanel) -> [NSObject] {
        AccessibleTree(panel).elements.filter { ($0.value(forKey: "accessibilityLabel") as? String)?.hasPrefix(start) == true }
    }

    @Test(arguments: [false, true]) func itsRowSaysWhyAndIsClearedWithTheOthers(isOnPage: Bool) async throws {
        await play(stopped: [("Checkout", .signIn)], done: ["Landing"], beside: [session("Works", .working)])
        let shell = stage.shell()
        defer { stage.end(shell) }
        shell.surfaces[9]?.handle(.clicked)
        let panel = try stage.panel(shell)
        if isOnPage {
            #expect(await eventually { stage.button("Sessions", in: panel) != nil })
            stage.button("Sessions", in: panel)?.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
            #expect(await eventually { stage.button("Back", in: panel) != nil })
        }
        #expect(await eventually { !elements("Checkout, shop, Stopped, Sign in again, 5 min. ago", in: panel).isEmpty })
        #expect((elements("Checkout, ", in: panel).first?.value(forKey: "accessibilityCustomActions") as? [NSAccessibilityCustomAction])?.map(\.name) == ["Clear"])
        #expect(await eventually { stage.button("Clear Stopped and Done", in: panel) != nil })
        stage.button("Clear Stopped and Done", in: panel)?.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
        #expect(await eventually { store.rows.map(\.session.name) == ["Works"] })
    }
}
