import Foundation
import Synchronization
import Transport

/// Who waits for an answer at the other end of one line. An answer goes to the request it was given for, once, or to nobody.
final class OpenRequests: Sendable {
    /// As many hooks as the helper lets in at once.
    static let most = 32
    /// More questions than that in a minute nobody answers: Claude is to ask them itself.
    static let mostInAMinute = 60
    /// How long the helper may take to say what became of an answer.
    static let patience = Duration.seconds(5)

    /// A request has an id of ours, so that a server can neither choose one nor name that of another computer.
    private struct Entry {
        let id = UUID()
        /// Set once an answer is on its way.
        var sending: Sending?
    }

    private struct Sending {
        let outcome: CheckedContinuation<WriteOutcome, Never>
        let late: Task<Void, Never>
    }

    private struct State {
        /// By the id the helper has given.
        var open: [RemoteFrame.ID: Entry] = [:]
        var allowance: Allowance
    }

    let events: AsyncStream<ServerEvent>
    private let tell: AsyncStream<ServerEvent>.Continuation
    private let line: any RemoteLine
    private let clock: LinkClock
    private let state: Mutex<State>

    init(_ line: any RemoteLine, clock: LinkClock) {
        self.line = line
        self.clock = clock
        state = Mutex(State(allowance: Allowance(Self.mostInAMinute, from: clock.now())))
        (events, tell) = AsyncStream.makeStream()
    }

    /// `false` when the helper has broken its word: an id comes once.
    func take(_ frame: RemoteFrame) -> Bool {
        state.withLock { state in
            guard state.open[frame.id] == nil, frame.id != RemoteFrame.nobody else { return false }
            guard state.open.count < Self.most, state.allowance.take(at: clock.now()),
                  let message = try? Envelope(reading: frame.payload)?.encoded()
            else {
                line.say(RemoteFrame(kind: .letGo, id: frame.id))
                return true
            }
            let entry = Entry()
            state.open[frame.id] = entry
            tell.yield(.received(RemoteConnection(id: entry.id, theirs: frame.id, requests: self), message))
            return true
        }
    }

    /// Of one whose answer is on its way the helper has more to say: whether that came in time.
    func left(_ id: RemoteFrame.ID) {
        state.withLock { state in
            if state.open[id]?.sending == nil { close(id, &state) }
        }
    }

    /// What became of an answer. Without one there is nothing to tell.
    func settle(_ id: RemoteFrame.ID, _ outcome: WriteOutcome) {
        state.withLock { state in
            guard let sending = state.open[id]?.sending else { return }
            sending.late.cancel()
            sending.outcome.resume(returning: outcome)
            close(id, &state)
        }
    }

    /// The line is over: whoever waits is told nothing by the helper, and of an answer on its way nobody knows.
    func end() {
        state.withLock { state in
            for (id, entry) in state.open {
                entry.sending?.late.cancel()
                entry.sending?.outcome.resume(returning: .partial)
                close(id, &state)
            }
        }
        tell.finish()
    }

    fileprivate func reply(to id: RemoteFrame.ID, _ payload: Data) async -> WriteOutcome {
        await withCheckedContinuation { continuation in
            state.withLock { state in
                guard let entry = state.open[id], entry.sending == nil else { return continuation.resume(returning: .nothing) }
                switch line.say(RemoteFrame(kind: .answer, id: id, payload: payload)) {
                case .complete:
                    let late = clock.after(Self.patience) { [weak self] in self?.settle(id, .partial) }
                    state.open[id]?.sending = Sending(outcome: continuation, late: late)
                case let failure:
                    continuation.resume(returning: failure)
                    close(id, &state)
                }
            }
        }
    }

    fileprivate func letGo(_ id: RemoteFrame.ID) {
        state.withLock { state in
            guard let entry = state.open[id], entry.sending == nil else { return }
            line.say(RemoteFrame(kind: .letGo, id: id))
            close(id, &state)
        }
    }

    private func close(_ id: RemoteFrame.ID, _ state: inout State) {
        guard let entry = state.open.removeValue(forKey: id) else { return }
        tell.yield(.closed(entry.id))
    }
}

/// One request that came by a line.
private struct RemoteConnection: Connection {
    let id: UUID
    let theirs: RemoteFrame.ID
    let requests: OpenRequests

    func reply(_ payload: Data) async -> WriteOutcome { await requests.reply(to: theirs, payload) }
    func close() { requests.letGo(theirs) }
}
