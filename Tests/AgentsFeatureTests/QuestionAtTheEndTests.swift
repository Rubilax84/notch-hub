@testable import AgentsFeature
import AppKit
import Core
@testable import HubKit
import HubStyle
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

/// A session that has ended its turn with a question.
@MainActor @Suite(.serialized, .timeLimit(.minutes(1)))
struct QuestionAtTheEndTests {
    private let stage = CardStage()
    private var store: AgentsStore { stage.desk.sessions }
    private static let began = Date.now - 310

    private func session(_ name: String, _ activity: Session.Activity, ago: Double = 0) -> Session {
        Session(id: SessionID(source: .test, value: name), name: name, folder: URL(filePath: "/work/shop"), activity: activity, since: Self.began - ago, processID: 1)
    }

    private func step(_ name: String) -> NextStep {
        NextStep(session: SessionID(source: .test, value: name), moment: Self.began - 5, question: "Which part first?")
    }

    private func row(_ name: String, _ activity: Session.Activity = .idle, isNews: Bool = true, cause: StopCause? = nil) -> SessionRow {
        SessionRow(session: session(name, activity), finished: FinishedTurn(ended: Self.began, isNews: isNews, cause: cause), question: OpenQuestion(step(name), isNews: isNews))
    }

    private func play(asking: [String], beside others: [Session] = [], ended: Session.Activity = .idle) async {
        let words = TurnQuestions(), stream = words.stream()
        await store.follow(ListSource(lists: [asking.map { session($0, .working, ago: 1000) } + others]))
        asking.forEach { words.tell(step($0)) }
        _ = words.stream() // ends the first
        await store.follow(stream)
        await store.follow(ListSource(lists: [asking.map { session($0, ended) } + others]))
    }

    @Test func theNotchNamesItInOrangeAndLightsUpOnce() async {
        await play(asking: ["Gallery"], beside: [session("Works", .working)])
        let module = stage.desk.module(), glance = module.glance()
        #expect(glance?.note?.title == "Gallery" && glance?.note?.state == "Asks" && glance?.note?.color == Palette.orange && glance?.note?.stays == false)
        #expect(glance?.urgency == .waiting && glance?.words == "1 asking" && glance?.label == "1 session with a question for you")
        #expect(module.happenings().map(\.color) == [Palette.orange] && HubSignal(title: "", happenings: module.happenings()).lasting == nil, "it has ended: no glow until somebody answers")
        #expect(!"\(String(describing: glance)) \(module.happenings())".contains("Which part"), "what is asked stands in the open hub only")
        #expect(ModuleContract.breaches(of: module) == [])
        store.markSeen()
        #expect(module.happenings().isEmpty && module.glance()?.words == "1 working" && store.rows.map(\.status) == [.asking, .working])
    }

    @Test func whoWaitsGoesBeforeIt() {
        let waits = SessionRow(session: session("Waits", .waiting), finished: nil)
        #expect(Glance(rows: [waits, row("Asks")])?.note?.title == "Waits")
        #expect(SessionRow.Status.waiting.rank < SessionRow.Status.asking.rank && SessionRow.Status.asking.rank < SessionRow.Status.working.rank)
    }

    @Test func aStoppedTurnIsStoppedAndNothingElse() {
        #expect(row("a", cause: .billing).status == .stopped && row("a", cause: .billing).question == nil)
        #expect(row("a").status == .asking && row("a", .background).status == .asking && row("a").state(at: .now) == "Asks")
    }

    @Test func oneHasATileOfItsOwnAndTheOthersAreRows() {
        let rows = [row("a"), row("b"), row("c")], working = (1...5).map { SessionRow(session: session("w\($0)", .working), finished: nil) }
        let tiles = SessionTiles(rows + working)
        #expect(tiles.asking?.session.name == "a" && tiles.others.map(\.session.name) == ["b", "c", "w1"] && tiles.moreOthers == 4)
        let waiting = (1...2).map { SessionRow(session: session("q\($0)", .waiting), finished: nil) }
        #expect(SessionTiles(waiting + rows).asking == nil && SessionTiles(waiting + rows).others.map(\.session.name) == ["a", "b"], "two that wait leave no room")
        var cleared: [String] = []
        func made(_ rows: [SessionRow]) -> [ModuleTile] { SessionTiles(rows).tiles(notes: [], clear: { cleared += $0.map(\.session.name) }) { _, _ in } }
        #expect(made(rows).map(\.isCalledFor) == [true, true] && made([row("a", isNews: false), row("b", isNews: false)]).map(\.isCalledFor) == [false, false])
        #expect(made(rows)[0].label() == "a asks, Which part first?")
        made(rows)[0].putAway?()
        #expect(cleared == ["a"])
    }

    @Test func puttingItAwayLeavesNothingOfItsTurn() async {
        await play(asking: ["Gallery"])
        store.clear(store.rows)
        #expect(store.rows.isEmpty && store.resting.map(\.session.name) == ["Gallery"])
        let module = stage.desk.module()
        #expect(module.section?.closed?.areThere() == true)
        module.section?.closed?.show()
        #expect(store.rows.map(\.status) == [.asking] && module.section?.closed?.areThere() == false)
        await play(asking: ["Server"], ended: .background)
        store.clear(store.rows)
        #expect(store.rows.map(\.status) == [.background])
    }

    @Test func clearingWhatIsDoneTakesNoQuestionAway() {
        let done = SessionRow(session: session("d", .idle), finished: FinishedTurn(ended: Self.began, isNews: true))
        #expect(ClearResultsButton.results(in: [row("a"), done]).map(\.session.name) == ["d"])
    }

    /// Its words end long before the cross. Whoever draws the cross has the whole tile fade before it, and not each line at its own end.
    @Test func theCrossCutsNothingOfTheWords() throws {
        func drawn(besideCross: Bool) throws -> Data {
            let renderer = ImageRenderer(content: QuestionTile(row: row("Gallery"), step: step("Gallery")) {}.frame(width: 436).environment(\.yieldsTrailingEdge, besideCross))
            let image = try #require(renderer.nsImage)
            return try #require(image.tiffRepresentation)
        }
        #expect(try drawn(besideCross: true) == drawn(besideCross: false))
    }

    @Test func theTileLeadsToTheSession() async throws {
        await play(asking: ["Gallery"])
        var opened: [String] = []
        let shell = stage.shell { opened.append($0.name); return true }
        defer { stage.end(shell) }
        shell.surfaces[9]?.handle(.clicked)
        let panel = try stage.panel(shell)
        #expect(await eventually { stage.button("Answer in \(AgentSource.test.called), Gallery", in: panel) != nil })
        stage.button("Answer in \(AgentSource.test.called), Gallery", in: panel)?.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
        #expect(await eventually { opened == ["Gallery"] })
        #expect(await eventually { store.rows.isEmpty } && store.hasClosed, "the user has gone to answer it")
    }

    @Test func whoeverGoesToTheSessionIsDoneWithItsQuestion() async throws {
        await play(asking: ["Gallery"])
        let missed = stage.desk.module { _ in false }, note = try #require(missed.glance()?.note?.id)
        #expect(!missed.openNote(note) && store.rows.map(\.status) == [.asking], "nothing was opened")
        #expect(stage.desk.module().openNote(note) == false && store.rows.first?.opens == false)
        await play(asking: ["Server"])
        let module = stage.desk.module()
        #expect(module.openNote(try #require(module.glance()?.note?.id)) && store.rows.isEmpty && store.hasClosed)
        store.showClosed()
        #expect(store.rows.map(\.status) == [.asking])
    }

    @Test func goingToASessionThatIsDoneClearsNothing() async throws {
        await store.follow(ListSource(lists: [[session("Landing", .working, ago: 1000)], [session("Landing", .idle)]]))
        let module = stage.desk.module()
        #expect(module.openNote(try #require(module.glance()?.note?.id)) && store.rows.map(\.status) == [.finished])
    }
}
