import Core
import Foundation
import Synchronization

/// What the sessions of Codex on this Mac have last asked leave for, until it is seen that they have been answered, here or in the terminal. Only which
/// session and when, and in memory only.
public final class CodexAsks: Sendable {
    static let most = 64

    private struct Ask {
        let session: String
        let asked: Date
    }

    private struct State {
        /// The latest at the end.
        var asks: [Ask] = []
        var listener: AsyncStream<Void>.Continuation?
    }

    private let state = Mutex(State())

    public init() {}

    /// Whatever else comes by is not for here.
    public func hear(_ event: RequestEvent) {
        guard case .arrived(let incoming) = event, incoming.request.source == .codex, let session = incoming.request.sessionID, incoming.request.showsItsAnswer else { return }
        state.withLock {
            $0.asks.removeAll { $0.session == session }
            $0.asks.append(Ask(session: session, asked: incoming.arrived))
            if $0.asks.count > Self.most { $0.asks.removeFirst() }
            $0.listener?.yield()
        }
    }

    /// One more has come. For one listener, the latest.
    func news() -> AsyncStream<Void> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { listener in
            state.withLock { $0.listener = listener }
        }
    }

    /// When the session asked for what it may still wait for.
    func open(_ session: String) -> Date? { state.withLock { $0.asks.last { $0.session == session }?.asked } }

    /// A later one than that is another.
    func close(_ session: String, asked: Date) { state.withLock { $0.asks.removeAll { $0.session == session && $0.asked == asked } } }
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
