@testable import AgentsFeature
import Core
import Foundation
@testable import HubKit
@testable import NotchShell
import SwiftUI
import TestSupport

/// A broker with cards of a test's own making, and the store that shows them. No socket.
@MainActor
final class Desk {
    /// The time the store goes by, moved by hand.
    final class Clock { var now = ContinuousClock.now }

    let broker: RequestBroker
    let clock = Clock()
    let sessions: AgentsStore
    let store: RequestStore
    /// What the store asked to wait for; ends when the test says so.
    private(set) var waits: [Duration] = []
    private var wakers: [CheckedContinuation<Void, Never>] = []
    let changes = ModuleChanges()
    /// Set it before the hub is made.
    var isAnsweringOff = false
    private var following: Task<Void, Never>?

    /// `time` is what the broker goes by, moved by hand as well. Without one it is the real one.
    init(lifetime: Duration = .seconds(60), time: TestClock? = nil) {
        broker = time.map { RequestBroker(lifetime: lifetime, clock: $0) } ?? RequestBroker(lifetime: lifetime)
        let relay = Relay()
        sessions = AgentsStore { [changes] in changes.tell() }
        store = RequestStore(broker: broker, now: { [clock] in clock.now }, sleep: { await relay.sleep($0) }) { [changes] in changes.tell() }
        relay.desk = self
        following = Task { [store] in await store.follow() }
    }

    deinit { following?.cancel() }

    @MainActor private final class Relay {
        weak var desk: Desk?
        func sleep(_ time: Duration) async {
            desk?.waits.append(time)
            await withCheckedContinuation { desk?.wakers.append($0) }
        }
    }

    func wake() {
        wakers.forEach { $0.resume() }
        wakers = []
    }

    @discardableResult
    func ask(
        _ text: String = "swift test --filter Checkout", as label: String = "command", tool: String? = "Bash", session: String? = "s", agent: String? = nil,
        profile: String? = nil, obstacle: NoticeReason? = nil, folder: String = "~/work/shop", more: [PermissionRequest.Part] = [], source: AgentSource = .test, reply: FakeReply = FakeReply()
    ) async -> RequestID {
        await admit(PermissionRequest(
            source: source, sessionID: session, agentID: agent, profile: profile, folder: folder, tool: tool,
            parts: [.init(label: label, text: text)] + more
        ), obstacle, reply)
    }

    /// Something else than leave for a tool.
    @discardableResult
    func ask(_ ask: Ask, folder: String = "~/work/shop", waits patience: Duration? = .seconds(660), reply: FakeReply = FakeReply()) async -> RequestID {
        await admit(PermissionRequest(source: .test, sessionID: "s", folder: folder, tool: "Asking", ask: ask), nil, reply, patience)
    }

    private func admit(_ request: PermissionRequest, _ obstacle: NoticeReason?, _ reply: FakeReply, _ patience: Duration? = nil) async -> RequestID {
        let id = RequestID()
        await broker.admit(IncomingRequest(id: id, request: request, obstacle: obstacle, patience: patience, reply: reply))
        return id
    }

    /// The front card is this one and its buttons are alive.
    func isFront(_ id: RequestID?) async -> Bool { await eventually { store.front?.id == id } }

    func pass(_ time: Duration = ClickGate<RequestID>.pause) { clock.now += time }

    func know(_ activity: Session.Activity = .waiting, name: String = "Checkout tests") async {
        await sessions.follow(ListSource(lists: [[Session(
            id: SessionID(source: .test, value: "s"), name: name, folder: URL(filePath: "/Users/me/work/shop"), activity: activity, since: .now - 40, processID: 1
        )]]))
    }

    /// As the mouse does it, down and up.
    func press(_ action: CardAction, _ id: RequestID) {
        store.pressed(on: id)
        store.click(action, on: id)
        store.pressEnded()
    }

    /// The hub of the app, with this module alone in it.
    func hub(open: @escaping (Session) -> Bool = { _ in true }) -> ModuleHub { ModuleHub([module(open: open)]) }

    func module(open: @escaping (Session) -> Bool = { _ in true }) -> HubModule {
        .agents(sessions: sessions, requests: store, changes: changes, isAnsweringOff: isAnsweringOff, open: open, run: {})
    }

    /// `isHovered`: as if the pointer were over every row at once, for there is none here.
    func shell(_ surroundings: Surroundings, reduceMotion: Bool = false, isHovered: Bool = false, isContrast: Bool = false, open: @escaping (Session) -> Bool = { _ in true }) -> NotchShell<AnyView> {
        let hub = hub(open: open)
        let shell = NotchShell(signal: hub.signal, surroundings: surroundings, onClose: { hub.seen() }) { page, dismiss in
            AnyView(HubView(hub: hub, page: page, dismiss: dismiss).environment(\._accessibilityReduceMotion, reduceMotion).environment(\.showsTileButtons, isHovered)
                .environment(\._colorSchemeContrast, isContrast ? .increased : .standard))
        }
        hub.start { shell.show($0) }
        return shell
    }
}

extension Question {
    static func test(_ text: String = "Which color?", _ labels: [String] = ["Red", "Blue", "Green"], detail: String = "", several: Bool = false) -> Question {
        Question(topic: "Color", text: text, options: labels.map { Option(label: $0, detail: detail) }, takesSeveral: several)
    }
}

extension SessionRow {
    /// Its turn has ended and nobody has looked since, or there is nothing to tell.
    init(session: Session, stoppedBy cause: StopCause, isNews: Bool = true) { self.init(session: session, finished: FinishedTurn(ended: session.since, isNews: isNews, cause: cause)) }
    init(session: Session, isFinished: Bool) { self.init(session: session, finished: isFinished ? FinishedTurn(ended: session.since, isNews: true) : nil) }
}
