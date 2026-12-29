import Foundation
import Synchronization

/// Time that moves only when told to.
public final class TestClock: Clock, Sendable {
    public typealias Instant = ContinuousClock.Instant
    private struct State {
        var now = ContinuousClock.now
        var tolerances: [Duration?] = []
        var sleepers: [UUID: (Instant, CheckedContinuation<Void, any Error>)] = [:]
    }

    private let state = Mutex(State())
    private let hearsCancellation: Bool

    /// A clock that does not hear a cancellation stands for a timer that had gone off just before it.
    public init(hearsCancellation: Bool = true) { self.hearsCancellation = hearsCancellation }

    public var now: Instant { state.withLock { $0.now } }
    public var minimumResolution: Duration { .zero }
    /// How many wait for a moment to come.
    public var sleeping: Int { state.withLock { $0.sleepers.count } }

    /// By how much each wait was allowed to be late.
    public var tolerances: [Duration?] { state.withLock { $0.tolerances } }

    public func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        let id = UUID()
        state.withLock { $0.tolerances.append(tolerance) }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let isOver = state.withLock { state in
                    if Task.isCancelled || state.now >= deadline { return true }
                    state.sleepers[id] = (deadline, continuation)
                    return false
                }
                if isOver { continuation.resume(with: Result { try Task.checkCancellation() }) }
            }
        } onCancel: {
            guard hearsCancellation else { return }
            state.withLock { $0.sleepers.removeValue(forKey: id) }?.1.resume(throwing: CancellationError())
        }
    }

    /// `wakes: false` is a Mac whose timers have not come round yet.
    public func advance(by time: Duration, wakes: Bool = true) {
        let due = state.withLock { state in
            state.now = state.now.advanced(by: time)
            guard wakes else { return [CheckedContinuation<Void, any Error>]() }
            let ids = state.sleepers.filter { $0.value.0 <= state.now }.map(\.key)
            return ids.compactMap { state.sleepers.removeValue(forKey: $0)?.1 }
        }
        due.forEach { $0.resume() }
    }
}
