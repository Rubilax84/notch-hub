@testable import AgentsFeature
import AppKit
import Core
@testable import NotchShell
import SwiftUI
import Testing

private func session(_ id: String, _ activity: Session.Activity, since: Double = 0, name: String? = nil) -> Session {
    Session(id: id, name: name ?? id, folder: URL(filePath: "/work/\(id)"), activity: activity, since: Date(timeIntervalSince1970: since), processID: 1)
}

private struct ListSource: SessionSource {
    let lists: [[Session]]
    func snapshots() -> AsyncStream<[Session]> {
        AsyncStream { continuation in
            lists.forEach { continuation.yield($0) }
            continuation.finish()
        }
    }
}

@MainActor
struct AgentsStoreTests {
    private final class Log { var signals: [HubSignal] = [] }

    @Test func putsTheMostUrgentFirstThenTheLatest() async {
        let store = AgentsStore { _ in }
        await store.follow(ListSource(lists: [
            [session("done", .working)],
            [session("odd", .unknown), session("old", .idle, since: 1), session("recent", .idle, since: 2), session("done", .idle),
             session("b", .working, since: 5), session("a", .working, since: 5), session("ask", .waiting)],
        ]))
        #expect(store.rows.map(\.id) == ["ask", "a", "b", "done", "recent", "old", "odd"])
        #expect(store.rows.map(\.status) == [.waiting, .working, .working, .finished, .idle, .idle, .unknown])
    }

    @Test func tellsTheShellOfEveryChange() async {
        let log = Log()
        let store = AgentsStore { log.signals.append($0) }
        await store.follow(ListSource(lists: [
            [session("a", .working), session("b", .working)],
            [session("a", .waiting), session("b", .working)],
            [session("a", .idle), session("b", .idle)],
        ]))
        store.markSeen()
        #expect(log.signals.map(\.state) == [.working, .waiting, .finished, .quiet])
        #expect(log.signals.map(\.count) == [2, 1, 1, 0])
        #expect(log.signals.map(\.label) == ["2 sessions working", "1 session waiting for you", "1 session finished", "Notch Hub, nothing is running"])
    }

    @Test(arguments: [[SessionRow.Status.idle], [.unknown], []])
    func isQuietWithNothingToTell(statuses: [SessionRow.Status]) {
        #expect(HubSignal(statuses).state == .quiet)
    }

    @Test(arguments: [
        (Session.Activity.working, 59.0, "Just now"), (.working, -5, "Just now"), (.working, 119, "1 min"), (.waiting, 7300, "2 hr"),
        (.idle, 59, "Just now"), (.idle, 7300, "2 hr. ago"), (.unknown, 180, "3 min. ago"),
    ])
    func tellsTheTime(activity: Session.Activity, elapsed: Double, expected: String) {
        let row = SessionRow(session: session("a", activity, since: Date.now.timeIntervalSince1970 - elapsed), isFinished: false)
        #expect(row.time(at: .now, locale: Locale(identifier: "en_US")) == expected)
    }

    @Test func everyStatusHasASymbolThatExists() {
        for status in SessionRow.Status.allCases {
            #expect(NSImage(systemSymbolName: status.symbol, accessibilityDescription: nil) != nil, "\(status)")
        }
    }
}

/// Pictures to look at, not a check: NOTCH_PICTURES=<folder> swift test --filter Pictures
@MainActor
struct Pictures {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["NOTCH_PICTURES"] != nil))
    func draw() async throws {
        let folder = URL(filePath: ProcessInfo.processInfo.environment["NOTCH_PICTURES"]!)
        let now = Date.now.timeIntervalSince1970
        let store = AgentsStore { _ in }
        let earlier = [session("notes", .working)]
        let long = "New homepage in its own worktree, with a very long name that does not fit"
        await store.follow(ListSource(lists: [earlier, [
            session("shop", .waiting, since: now - 40, name: "Checkout tests"), session("site", .working, since: now - 700, name: long),
            session("notes", .idle, since: now - 200, name: "Release notes"), session("api", .idle, since: now - 9000, name: "Slow query"),
        ]]))
        let empty = AgentsStore { _ in }
        let size = CGSize(width: 185, height: 32)
        let away = CGRect(x: -20000, y: -20000, width: 1512, height: 982)
        for (name, surface, mode, shown) in [
            ("notch-compact", Surface.notch(size), NotchMode.collapsed, store), ("notch-open", .notch(size), .pinned, store),
            ("capsule-compact", .capsule, .collapsed, store), ("capsule-open", .capsule, .pinned, store), ("notch-empty", .notch(size), .pinned, empty),
        ] {
            let model = SurfaceModel(signal: shown.signal, surface: surface)
            model.mode = mode
            let view = SurfaceView(model: model, title: "Sessions", onHover: { _ in }, onClick: {}) { SessionListView(store: shown) { _ in } }
            let panel = NotchPanel(content: view.background(Color.blue))
            panel.setFrame(model.layout.windowFrame(on: away, isOpen: mode.isOpen), display: true)
            panel.orderFrontRegardless()
            try await Task.sleep(for: .milliseconds(500))
            let content = try #require(panel.contentView)
            let bitmap = try #require(content.bitmapImageRepForCachingDisplay(in: content.bounds))
            content.cacheDisplay(in: content.bounds, to: bitmap)
            try #require(bitmap.representation(using: .png, properties: [:])).write(to: folder.appending(path: "\(name).png"))
            panel.orderOut(nil)
        }
    }
}
