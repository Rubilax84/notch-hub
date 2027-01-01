import Synchronization

/// Lets somebody else end a piece of work in the middle, at any time: before it has begun, while it runs and when it is over.
final class Stopper: Sendable {
    private struct State {
        var isStopped = false
        var end: (@Sendable () -> Void)?
    }

    private let state = Mutex(State())

    var isStopped: Bool { state.withLock { $0.isStopped } }

    func stop() {
        state.withLock { state in
            state.isStopped = true
            state.end?()
        }
    }

    /// Does `work`, which `end` can end from another thread. `end` is not called once this is over, so it may use what belongs to the work.
    /// `nil` when it was stopped before.
    func during<Result>(_ work: () -> Result, end: @escaping @Sendable () -> Void) -> Result? {
        let mayBegin = state.withLock { state in
            state.end = end
            return !state.isStopped
        }
        defer { state.withLock { $0.end = nil } }
        return mayBegin ? work() : nil
    }
}
