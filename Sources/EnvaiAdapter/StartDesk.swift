import Foundation
import Quarantine
import Synchronization
import Transport

/// The one start that waits for the user, with the line on which envai waits for the answer.
///
/// The listener is told only after the state is let go of: to tell it wakes its task, and when that task is being cancelled, `leave` waits for the state.
final class StartDesk: Sendable {
    private struct State {
        var listener: AsyncStream<StartEvent>.Continuation?
        var waiting: (any Connection)?
    }

    private let state = Mutex(State())

    func starts() -> AsyncStream<StartEvent> {
        AsyncStream { continuation in
            state.withLock { $0.listener = continuation }
            continuation.onTermination = { [weak self] _ in self?.leave() }
        }
    }

    /// Whether it is asked about. A second one is not: nobody can read two cards, and envai then stops the start by itself.
    func takes(_ start: StoppedStart, on connection: any Connection) -> Bool {
        let listener = state.withLock { state -> AsyncStream<StartEvent>.Continuation? in
            guard let listener = state.listener, state.waiting == nil else { return nil }
            state.waiting = connection
            return listener
        }
        listener?.yield(.asks(start))
        return listener != nil
    }

    /// Whoever was on this line has hung up.
    func closed(_ id: UUID) {
        let listener = state.withLock { state -> AsyncStream<StartEvent>.Continuation? in
            guard state.waiting?.id == id else { return nil }
            state.waiting = nil
            return state.listener
        }
        listener?.yield(.over(id))
    }

    func answer(_ id: UUID, with text: String) async {
        let connection = state.withLock { state -> (any Connection)? in
            guard let waiting = state.waiting, waiting.id == id else { return nil }
            state.waiting = nil
            return waiting
        }
        _ = await connection?.reply(Data(text.utf8))
    }

    /// Nobody is there to ask the user.
    private func leave() {
        let connection = state.withLock { state in
            defer { state = State() }
            return state.waiting
        }
        connection?.close()
    }
}
