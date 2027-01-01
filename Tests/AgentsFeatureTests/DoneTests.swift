@testable import AgentsFeature
import AppKit
import Core
@testable import HubKit
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

/// A result stays in the hub until the user puts it away.
@MainActor @Suite(.serialized, .timeLimit(.minutes(1)))
struct DoneTests {
    private let stage = CardStage()
    private var store: AgentsStore { stage.desk.sessions }
    private static let began = Date.now - 310

    private func session(_ name: String, _ activity: Session.Activity, ago: Double = 0) -> Session {
        Session(id: SessionID(source: .test, value: name), name: name, folder: URL(filePath: "/work/shop"), activity: activity, since: Self.began - ago, processID: 1)
    }

    /// `done` have ended one after the other, the first of them last.
    private func play(done: [String], beside others: [Session] = []) async {
        await store.follow(ListSource(lists: [
            done.map { session($0, .working, ago: 1000) } + others, done.enumerated().map { session($1, .idle, ago: Double($0)) } + others,
        ]))
    }

    private var names: [String] { store.rows.map(\.session.name) }
    private var done: [String] { store.rows.filter { $0.status == .finished }.map(\.session.name) }

    // MARK: The closed notch and the list

    @Test func lookingQuietsTheNotchAndLeavesTheList() async {
        let module = stage.desk.module()
        await play(done: ["Checkout", "Landing"])
        #expect(module.glance()?.words == "2 done" && module.glance()?.note?.title == "Checkout" && module.happenings().count == 2)
        store.markSeen()
        #expect(module.glance() == nil && module.happenings().isEmpty && done == ["Checkout", "Landing"])
        #expect(ModuleContract.breaches(of: module).isEmpty)
        await store.follow(ListSource(lists: [[session("Checkout", .idle), session("Landing", .working, ago: -5)], [session("Checkout", .idle), session("Landing", .idle, ago: -9)]]))
        #expect(module.glance()?.words == "1 done" && module.glance()?.note?.title == "Landing" && module.happenings().count == 1, "only what came since")
        store.markSeen()
        await store.follow(ListSource(lists: [[session("Checkout", .idle), session("Landing", .waiting)]]))
        #expect(module.glance()?.words == "1 waiting" && module.glance()?.note?.title == "Landing")
    }

    /// The clocks of two computers differ, so what is news need not have ended last.
    @Test func theWordsNameWhatIsNews() {
        let seen = SessionRow(session: session("Seen", .idle), finished: FinishedTurn(ended: Self.began, isNews: false))
        let new = SessionRow(session: session("New", .idle, ago: 60), finished: FinishedTurn(ended: Self.began - 60, isNews: true))
        #expect(Glance(rows: [seen, new])?.note?.title == "New" && Glance(rows: [seen, new])?.text == "1" && Glance(rows: [seen]) == nil)
    }

    @Test func onlyWhatWasDrawnIsPutAway() async {
        var changes = 0
        let store = AgentsStore { changes += 1 }
        await store.follow(ListSource(lists: [[session("a", .working), session("b", .working)], [session("a", .idle), session("b", .idle), session("asks", .waiting), session("works", .working)]]))
        let drawn = store.rows
        await store.follow(ListSource(lists: [[session("a", .working, ago: -5), session("b", .idle)], [session("a", .idle, ago: -9), session("b", .idle), session("asks", .waiting), session("works", .working)]]))
        changes = 0
        store.clear(drawn)
        #expect(store.rows.map(\.session.name) == ["asks", "works", "a"] && store.rows.last?.status == .finished && changes == 1, "a has something newer to tell")
        #expect(store.resting.map(\.session.name) == ["b"], "it is still there among the idle ones")
    }

    /// Those that wait or work keep their places, however many have ended.
    @Test func manyThatEndedPushNobodyOut() async {
        await play(done: (1...9).map { "Done \($0)" }, beside: [session("Asks", .waiting, ago: 5000), session("Works", .working, ago: 5000)])
        #expect(names.prefix(4) == ["Asks", "Works", "Done 1", "Done 2"], "the newest first")
        let tiles = SessionTiles(store.rows)
        #expect(tiles.waiting.map(\.session.name) == ["Asks"] && tiles.others.map(\.session.name) == ["Works", "Done 1", "Done 2"] && tiles.moreOthers == 7)
    }

    @Test func onlyOneThatRestsHasAResultToPutAway() {
        for activity in [Session.Activity.working, .waiting, .background, .unknown, .idle] {
            let row = SessionRow(session: session("a", activity), finished: FinishedTurn(ended: Self.began, isNews: true))
            #expect((row.finished != nil) == (activity == .idle) && (row.status == .finished) == (activity == .idle))
        }
    }

    // MARK: In the hub

    private func open(isHovered: Bool = false, log: @escaping (String) -> Void = { _ in }) async throws -> (shell: NotchShell<AnyView>, panel: NotchPanel) {
        let shell = stage.desk.shell(Surroundings(screens: { [stage] in stage.world.screens }, pointer: { .zero }, announce: { _ in }), isHovered: isHovered) { log($0.name); return true }
        shell.arrange()
        shell.surfaces[9]?.handle(.clicked)
        return (shell, try stage.panel(shell))
    }

    private func row(_ name: String, in panel: NSPanel) -> NSObject? {
        AccessibleTree(panel).elements.first { ($0.value(forKey: "accessibilityLabel") as? String)?.hasPrefix("\(name), ") == true }
    }

    private func actions(_ name: String, in panel: NSPanel) -> [NSAccessibilityCustomAction] {
        row(name, in: panel)?.value(forKey: "accessibilityCustomActions") as? [NSAccessibilityCustomAction] ?? []
    }

    private func press(_ title: String, in panel: NSPanel) async {
        #expect(await eventually { stage.button(title, in: panel) != nil }, "no button \(title)")
        stage.button(title, in: panel)?.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
    }

    @Test func aClickOnTheRowOpensAndPutsNothingAway() async throws {
        await play(done: ["Checkout"])
        let module = stage.desk.module(), words = try #require(module.glance()?.note?.id)
        #expect(module.openNote(words) && done == ["Checkout"], "nor one on the words of the closed notch")
        var opened: [String] = []
        let (shell, panel) = try await open { opened.append($0) }
        defer { stage.end(shell) }
        await press("Checkout, shop, Done, 5 min. ago", in: panel)
        #expect(await eventually { opened == ["Checkout"] && shell.surfaces[9]?.model.mode == .collapsed })
        #expect(done == ["Checkout"])
    }

    @Test func forVoiceOverItIsAnActionOfWhatHasEndedOnly() async throws {
        await play(done: ["Checkout"], beside: [session("Works", .working), session("Asks", .waiting)])
        let (shell, panel) = try await open()
        defer { stage.end(shell) }
        #expect(await eventually { actions("Checkout", in: panel).map(\.name) == ["Clear"] })
        #expect(row("Works", in: panel) != nil && actions("Works", in: panel).isEmpty && actions("Asks", in: panel).isEmpty)
        #expect(stage.button("Clear Done", in: panel) == nil, "for one its cross is enough")
        #expect(actions("Checkout", in: panel).first?.handler?() == true)
        #expect(await eventually { done.isEmpty && row("Checkout", in: panel) == nil })
        #expect(shell.surfaces[9]?.model.mode == .pinned, "the hub stays open")
    }

    /// Where the cross stands on a tile of Code: 8 pt from its edge, 24 wide.
    @Test(arguments: [false, true]) func theCrossPutsAwayAndOpensNothing(isOnPage: Bool) async throws {
        await play(done: ["Checkout", "Landing"], beside: [session("Works", .working)])
        var opened: [String] = []
        let (shell, panel) = try await open(isHovered: true) { opened.append($0) }
        defer { stage.end(shell) }
        if isOnPage { await press("Sessions", in: panel) }
        #expect(await eventually { row("Landing", in: panel) != nil && (stage.button("Back", in: panel) != nil) == isOnPage })
        func cross(_ name: String) async throws -> CGPoint {
            var frame = CGRect.zero, looks = 0
            #expect(try await eventually {
                let next = try #require(row(name, in: panel)?.value(forKey: "accessibilityFrame") as? NSValue).rectValue
                (frame, looks) = (next, next == frame ? looks + 1 : 0)
                try await Task.sleep(for: .milliseconds(10))
                return looks == 30
            }, "the rows never come to rest")
            return CGPoint(x: frame.maxX + 4 - 20, y: frame.midY)
        }
        for (name, left) in [("Landing", ["Checkout"]), ("Works", ["Checkout"])] {
            try await Mouse.click(at: cross(name), in: panel)
            #expect(await eventually { done == left && opened == (name == "Works" ? ["Works"] : []) }, "one that works has no cross there")
        }
    }

    @Test func inTheOverviewOnlyThoseInSightArePutAwayAtOnce() async throws {
        await play(done: (1...6).map { "Done \($0)" }, beside: [session("Works", .working)])
        let (shell, panel) = try await open()
        defer { stage.end(shell) }
        await press("Clear Done", in: panel)
        #expect(await eventually { done == ["Done 4", "Done 5", "Done 6"] }, "three had room beside the one that works")
        #expect(await eventually { row("Done 6", in: panel) != nil })
        await press("Clear Done", in: panel)
        #expect(await eventually { names == ["Works"] && stage.button("Clear Done", in: panel) == nil })
    }

    @Test func onThePageAllOfThemArePutAwayAtOnce() async throws {
        await play(done: (1...6).map { "Done \($0)" }, beside: [session("Works", .working), session("Rests", .idle)])
        let (shell, panel) = try await open()
        defer { stage.end(shell) }
        await press("Sessions, 3 more, 1 idle", in: panel)
        #expect(await eventually { row("Rests", in: panel) != nil && stage.button("Clear Done", in: panel) != nil })
        let height = { (name: String) in (row(name, in: panel)?.value(forKey: "accessibilityFrame") as? NSValue)?.rectValue ?? .zero }
        try await stage.settle()
        #expect(height("Done 6").minY - height("Rests").maxY == ClearResultsButton.height, "right below the last of them, and it has its room")
        let tall = try #require(shell.surfaces[9]).model.drawnSize.height
        await press("Clear Done", in: panel)
        #expect(await eventually { names == ["Works"] && store.resting.count == 7 && stage.button("Clear Done", in: panel) == nil })
        #expect(await eventually { shell.surfaces[9]?.model.drawnSize.height == tall - ClearResultsButton.height }, "as many rows, and no button")
    }
}

/// To look at, not a check: NOTCH_PICTURES=<folder>
@MainActor @Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["NOTCH_PICTURES"] != nil))
struct DonePictures {
    @Test(arguments: ["one", "two", "many", "long", "far", "idle", "stopped", "stopped-many"], [false, true])
    func done(kind: String, isPage: Bool) async throws {
        for look in ["", "-pointer", "-contrast"] { try await draw(kind, isPage: isPage, look) }
    }

    private func draw(_ kind: String, isPage: Bool, _ look: String) async throws {
        let stage = CardStage(), store = stage.desk.sessions, now = Date.now
        func session(_ name: String, _ project: String, _ activity: Session.Activity, _ minutes: Double, on computer: String? = nil) -> Session {
            Session(id: SessionID(source: AgentSource(name: "Claude", computer: computer), value: name), name: name, folder: URL(filePath: "/work/\(project)"), activity: activity, since: now - minutes * 60, processID: 1)
        }
        let long = "New homepage in its own worktree, with a very long name that does not fit", server = kind == "far" ? "build-vm" : nil
        let all: [(String, String)] = [("Slow query", "api"), ("Release notes", "docs"), ("Icons", "app"), ("Payments", "shop"), ("Import of last year", "shop"), ("Search", "api"), ("Dark mode", "app")]
        let done = switch kind {
        case "one": Array(all.prefix(1))
        case "two", "far", "idle", "stopped": Array(all.prefix(2))
        case "long": [(long, "landing"), ("Slow query", "a-project-with-a-long-name-of-its-own")]
        default: all
        }
        let others = [session("Checkout tests", "shop", .waiting, 1, on: server), session("New homepage", "landing", .working, 5, on: server)] + (kind == "idle" ? [session("Old one", "app", .idle, 600), session("Older one", "app", .idle, 900)] : [])
        let source = AgentSource(name: "Claude", computer: server)
        if kind == "idle" { store.showsIdle = true }
        await store.follow(ListSource(lists: [
            done.map { session($0.0, $0.1, .working, 60, on: server) } + others, done.enumerated().map { session($1.0, $1.1, .idle, Double($0 * 7 + 2), on: server) } + others,
        ], source: source))
        let causes: [StopCause] = switch kind { case "stopped": [.tooManyRequests]; case "stopped-many": [.tooManyRequests, .signIn, .billing, .other]; default: [] }
        let stops = TurnStops(), stream = stops.stream()
        for (place, cause) in causes.enumerated() { stops.tell(TurnStop(session: SessionID(source: source, value: done[place].0), moment: now - Double(place * 7 + 2) * 60, cause: cause)) }
        _ = stops.stream() // ends the first
        await store.follow(stream)
        let shell = stage.desk.shell(Surroundings(screens: { stage.world.screens }, pointer: { .zero }, announce: { _ in }), isHovered: look == "-pointer", isContrast: look == "-contrast")
        defer { stage.end(shell) }
        shell.arrange()
        let panel = try stage.panel(shell)
        shell.surfaces[9]?.handle(.clicked)
        if isPage {
            func tile() -> NSObject? { AccessibleTree(panel).elements.first { ($0.value(forKey: "accessibilityLabel") as? String)?.hasPrefix("Sessions") == true && ($0.value(forKey: "accessibilityRole") as? String) == "AXButton" } }
            #expect(await eventually { tile() != nil })
            tile()?.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
        }
        try await stage.settle()
        let content = try #require(panel.contentView), bitmap = try #require(content.bitmapImageRepForCachingDisplay(in: content.bounds))
        content.cacheDisplay(in: content.bounds, to: bitmap)
        let file = "done-\(isPage ? "page" : "overview")-\(kind)\(look).png"
        try bitmap.representation(using: .png, properties: [:])?.write(to: URL(filePath: ProcessInfo.processInfo.environment["NOTCH_PICTURES"]!).appending(path: file))
    }
}
