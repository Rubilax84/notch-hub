import Synchronization

/// Says that another try may go better than the last: this Mac has woken, or is in another network. It is kept until somebody asks,
/// so that one which comes in the middle of a try is not lost.
public final class Nudge: Sendable {
    private struct State {
        var count = 0
        var waiting: [Int: CheckedContinuation<Void, Never>] = [:]
        var next = 0
    }

    private let state = Mutex(State())

    public init() {}

    public func tell() {
        let waiting = state.withLock { state in
            state.count += 1
            defer { state.waiting = [:] }
            return state.waiting.values
        }
        waiting.forEach { $0.resume() } // not under the lock: whoever is woken may be being cancelled just now, and that asks for it too
    }

    /// How many there have been.
    var count: Int { state.withLock { $0.count } }

    /// Returns once there have been more than `count`, or when it is cancelled.
    func comes(after count: Int) async {
        let id = state.withLock { state in
            state.next += 1
            return state.next
        }
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let isOver = state.withLock { state in
                    if Task.isCancelled || state.count > count { return true }
                    state.waiting[id] = continuation
                    return false
                }
                if isOver { continuation.resume() }
            }
        } onCancel: {
            state.withLock { $0.waiting.removeValue(forKey: id) }?.resume()
        }
    }
}
