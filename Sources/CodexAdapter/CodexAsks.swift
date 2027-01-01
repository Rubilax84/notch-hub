import Core
import Foundation
import HookRequests
import Synchronization

/// What the sessions of Codex, here and on servers, have last asked leave for, until it is seen that they have been answered, in the hub or in the
/// terminal. Only which session and when, and in memory only.
///
/// The listeners are told only after the state is let go of: to tell one wakes its task, and when that task is being cancelled, its end waits for the
/// state.
public final class CodexAsks: Sendable {
    /// Of each computer.
    static let most = 64

    private struct Ask {
        let session: SessionID
        let request: RequestID
        let asked: Date
        let showsItsAnswer: Bool
        /// The hook is still there, and until it ends Codex goes no further.
        var isHeld = true
    }

    private struct State {
        /// The latest at the end.
        var asks: [Ask] = []
        var listeners: [UUID: AsyncStream<Void>.Continuation] = [:]
    }

    private let state = Mutex(State())

    public init() {}

    /// Whatever else comes by is not for here.
    public func hear(_ event: RequestEvent) {
        switch event {
        case .arrived(let incoming):
            guard incoming.request.source.name == AgentSource.codex.name, let session = incoming.request.session, session.value.isSessionID else { return }
            let ask = Ask(session: session, request: incoming.id, asked: incoming.arrived, showsItsAnswer: incoming.request.showsItsAnswer)
            change {
                $0.keep(ask, of: \.session, most: Self.most)
                return true
            }
        case .closed(let id):
            change {
                guard let index = $0.firstIndex(where: { $0.request == id }) else { return false }
                $0[index].isHeld = false
                return true
            }
        }
    }

    /// `act` says whether there is something to tell.
    private func change(_ act: (inout [Ask]) -> Bool) {
        let listeners = state.withLock { act(&$0.asks) ? Array($0.listeners.values) : [] }
        listeners.forEach { $0.yield() }
    }

    /// Something has changed here.
    func news() -> AsyncStream<Void> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { listener in
            let id = UUID()
            state.withLock { $0.listeners[id] = listener }
            listener.onTermination = { [weak self] _ in self?.state.withLock { $0.listeners[id] = nil } }
        }
    }

    /// Since when a session at work waits for leave. Nothing tells of an answer, but what follows it can be seen: the command begins, the result of what
    /// was refused or is over is written down, or the turn ends. `signs` are the last times of those. What was seen once holds: the command may be over
    /// before its result is there. Where no sign can be looked for (`seesAnswers`), or none comes, it is known only for as long as the hook is there.
    /// A sign of `doubtful` may be older than it looks: for as long as it is among them nobody can say that the session waits, and it ends nothing.
    /// Of a question from a time still to come, as after the clock was set back, no sign could be told from an older one: it is not waited for.
    func waiting(_ session: SessionID, signs: [Date?], doubtful: [Date?] = [], seesAnswers: Bool = true, now: Date = .now) -> Date? {
        state.withLock {
            guard let index = $0.asks.firstIndex(where: { $0.session == session }) else { return nil }
            let ask = $0.asks[index]
            func follows(_ sign: Date?) -> Bool { sign.map { $0 > ask.asked } ?? false }
            if ask.asked <= now, ask.isHeld || ask.showsItsAnswer && seesAnswers, !signs.contains(where: follows) {
                return doubtful.contains(where: follows) ? nil : ask.asked
            }
            $0.asks.remove(at: index)
            return nil
        }
    }

    /// Nobody hears any more how they go on there.
    public func forget(_ source: AgentSource) { state.withLock { $0.asks.removeAll { $0.session.source == source } } }
}

private extension PermissionRequest {
    /// Whether anything can be seen once the user has said yes: a command begins, a change to files is made at once. A tool of a server may run for
    /// minutes without a sign, and so does a command that had begun already and asks for the network alone.
    var showsItsAnswer: Bool {
        switch tool {
        case "Bash": !parts.contains { $0.label == "description" && $0.text.hasPrefix("network-access ") }
        case "apply_patch": true
        default: false
        }
    }
}
