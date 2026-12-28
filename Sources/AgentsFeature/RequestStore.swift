import Core
import HubKit
import NotchShell
import Observation
import SwiftUI

/// What a button of a card does.
enum CardAction {
    case allow, deny
    /// Takes the card away; the agent's own window decides.
    case leave
    /// Shows the session. The card goes when that has worked.
    case open(() -> Bool)
}

/// The broker's cards as the screen shows them, and the way of a click back to the broker.
@MainActor @Observable
public final class RequestStore {
    /// How long "check in Claude" stands when nobody dismisses it, as long as a card.
    static let aftermath = Duration.seconds(60)

    public private(set) var front: CardFace?
    public private(set) var count = 0
    /// The end of the front card's text has been on the screen: before that there is no allowing it.
    private(set) var isRead = false

    @ObservationIgnored private var queue = CardQueue()
    @ObservationIgnored private var gate = ClickGate<RequestID>()
    @ObservationIgnored private let broker: RequestBroker
    @ObservationIgnored private let now: () -> ContinuousClock.Instant
    @ObservationIgnored private let sleep: (Duration) async throws -> Void
    @ObservationIgnored private let onChange: () -> Void

    public convenience init(broker: RequestBroker, onChange: @escaping () -> Void) {
        self.init(broker: broker, now: { .now }, sleep: { try await Task.sleep(for: $0) }, onChange: onChange)
    }

    init(
        broker: RequestBroker, now: @escaping () -> ContinuousClock.Instant,
        sleep: @escaping (Duration) async throws -> Void, onChange: @escaping () -> Void
    ) {
        self.broker = broker
        self.now = now
        self.sleep = sleep
        self.onChange = onChange
    }

    /// Runs for as long as the broker lives.
    public func follow() async {
        for await latest in await broker.snapshots() {
            queue.receive(latest)
            refresh()
        }
    }

    // MARK: What the view reports

    /// The card has been laid out anew, or stands on another display.
    func moved() { gate.changed(at: now()) }

    func reachedEnd(of id: RequestID) {
        if front?.id == id, !isRead { isRead = true }
    }

    func pressed(on id: RequestID) { gate.pressed(on: id, at: now()) }
    func pressEnded() { gate.pressEnded() }

    func click(_ action: CardAction, on id: RequestID) {
        guard gate.takesClick(on: id, at: now()), let front, front.id == id else { return }
        switch (action, front.kind) {
        case (.allow, .request(let deadline)):
            if isRead { answer(.allow, front, deadline) }
        case (.deny, .request(let deadline)): answer(.deny, front, deadline)
        case (.leave, _): letGo(front)
        case (.open(let show), _): if show() { letGo(front) }
        case (.allow, _), (.deny, _): break
        }
    }

    // MARK: What becomes of a card

    private func answer(_ decision: Decision, _ face: CardFace, _ deadline: ContinuousClock.Instant) {
        queue.keep(face, as: .sending(deadline: deadline))
        refresh()
        Task {
            switch await broker.decide(face.id, decision) {
            case .sent: drop(face.id)
            case .gone: standUnconfirmed(face, isCertain: true)
            case .uncertain: standUnconfirmed(face, isCertain: false)
            }
        }
    }

    private func standUnconfirmed(_ face: CardFace, isCertain: Bool) {
        queue.keep(face, as: .unconfirmed(isCertain: isCertain))
        refresh()
        Task {
            repeat { try? await sleep(Self.aftermath) } while isBehind(face.id) // nobody can have read it there
            drop(face.id)
        }
    }

    private func isBehind(_ id: RequestID) -> Bool { front?.id != id && queue.faces.contains { $0.id == id } }

    private func letGo(_ face: CardFace) {
        drop(face.id)
        Task { await broker.leaveToAgent(face.id) } // does nothing for one that is over
    }

    private func drop(_ id: RequestID) {
        queue.drop(id)
        refresh()
    }

    private func refresh() {
        let faces = queue.faces, next = faces.first
        if next?.id != front?.id { isRead = false }
        if next != front { gate.changed(at: now()) }
        withAnimation(Motion.change) { (front, count) = (next, faces.count) }
        onChange()
    }
}
