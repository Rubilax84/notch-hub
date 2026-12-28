import Foundation
import Quarantine
import Synchronization
import Transport

/// The one start that waits for the user, with the line on which envai waits for the answer.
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
        state.withLock { state in
            guard let listener = state.listener, state.waiting == nil else { return false }
            state.waiting = connection
            listener.yield(.asks(start))
            return true
        }
    }

    /// Whoever was on this line has hung up.
    func closed(_ id: UUID) {
        state.withLock { state in
            guard state.waiting?.id == id else { return }
            state.waiting = nil
            state.listener?.yield(.over(id))
        }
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
