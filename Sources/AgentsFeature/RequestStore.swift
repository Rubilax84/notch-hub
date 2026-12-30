import Core
import HubKit
import NotchShell
import Observation
import SwiftUI

/// What a button of a card does.
enum CardAction {
    case allow, deny
    case approvePlan(WorkMode)
    case keepPlanning
    /// An option of the question on that page. Where nothing else is asked it is the answer.
    case mark(Int, page: Int)
    case next, back, send
    /// Takes the card away; the agent's own window decides.
    case leave
    /// Shows the session. The card goes when that has worked.
    case open(() -> Bool)
}

/// The broker's cards as the screen shows them, and the way of a click back to the broker.
@MainActor @Observable
public final class RequestStore {
    public private(set) var front: CardFace?
    public private(set) var count = 0
    /// What the user has read of the front card and marked on it. `nil` without one.
    private(set) var progress: CardProgress?
    var isRead: Bool { progress?.isRead == true }
    /// How agents are to go on after every plan. `nil` where the user says it each time. Other buttons stand under the pointer then.
    public var modeAfterPlan: WorkMode? { didSet { if modeAfterPlan != oldValue { gate.changed(at: now()) } } }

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

    /// The end of the page has been on the screen.
    func reachedEnd(of id: RequestID, page: Int = 0) {
        if front?.id == id, page == progress?.page, !isRead { progress?.reachedEnd(of: page) }
    }

    func pressed(on id: RequestID) { gate.pressed(on: id, at: now()) }
    func pressEnded() { gate.pressEnded() }

    func click(_ action: CardAction, on id: RequestID) {
        guard gate.takesClick(on: id, at: now()), let front, front.id == id else { return }
        switch (action, front.kind) {
        case (.leave, _): letGo(front)
        case (.open(let show), _): if show() { letGo(front) }
        case (_, .request(let deadline)):
            let page = progress?.page
            if let answer = progress?.take(action) { send(answer, front, deadline) }
            if progress?.page != page { gate.changed(at: now()) } // another question stands under the pointer
        case (_, .sending), (_, .notice), (_, .unconfirmed): break
        }
    }

    // MARK: What becomes of a card

    private func send(_ answer: Answer, _ face: CardFace, _ deadline: ContinuousClock.Instant) {
        queue.keep(face, as: .sending(deadline: deadline))
        refresh()
        Task {
            switch await broker.decide(face.id, answer) {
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
            repeat { try? await sleep(RequestBroker.aftermath) } while isBehind(face.id) // nobody can have read it there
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
        if next?.id != front?.id { progress = next.map { CardProgress($0.request.ask) } }
        if next != front { gate.changed(at: now()) }
        withAnimation(Motion.change) { (front, count) = (next, faces.count) }
        onChange()
    }
}
