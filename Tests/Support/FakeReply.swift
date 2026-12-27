import Core
import Synchronization

/// Keeps to the contract of a reply channel and remembers what was asked of it.
public final class FakeReply: ReplyChannel {
    private struct State { var sent: [Decision] = []; var isReleased = false }
    private let state = Mutex(State())
    private let delivery: Delivery
    private let gate: AsyncStream<Void>?

    /// `delivery` is what becomes of the first answer. `gate` holds it back until it ends.
    public init(_ delivery: Delivery = .sent, gate: AsyncStream<Void>? = nil) {
        self.delivery = delivery
        self.gate = gate
    }

    /// Every attempt, also one that came too late.
    public var sent: [Decision] { state.withLock { $0.sent } }
    public var isReleased: Bool { state.withLock { $0.isReleased } }

    public func send(_ decision: Decision) async -> Delivery {
        let isFirst = state.withLock { state in
            state.sent.append(decision)
            return state.sent.count == 1 && !state.isReleased
        }
        guard isFirst else { return .gone }
        if let gate { for await _ in gate {} }
        return delivery
    }

    public func release() { state.withLock { $0.isReleased = true } }
}
