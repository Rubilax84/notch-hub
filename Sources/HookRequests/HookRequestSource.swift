import Core
import Foundation
import Transport

/// Permission requests, as `notch-hook` brings them from the agents that have it.
public struct HookRequestSource: RequestSource {
    /// The label that names the agent. Left out by the hook where nobody has told it.
    static let agentLabel = "NOTCH_AGENT"
    /// How many seconds the hook waits. Left out by one of an earlier hub.
    static let patienceLabel = "NOTCH_PATIENCE"
    /// The hub is done with a request so much before its hook gives up, however late the request has come here.
    static let margin = Duration.seconds(10)

    private let connections: AsyncStream<ServerEvent>
    private let dialects: [any HookDialect]
    private let hear: @Sendable (Data) -> Void

    /// `connections` has one reader, so `events()` is for one call. `hear` is given what is no request: a hook that only tells something waits for no
    /// answer. Without it, as in an earlier hub, such a message is refused without a word.
    public init(connections: AsyncStream<ServerEvent>, dialects: [any HookDialect], hear: @escaping @Sendable (Data) -> Void = { _ in }) {
        self.connections = connections
        self.dialects = dialects
        self.hear = hear
    }

    public func events() -> AsyncStream<RequestEvent> {
        AsyncStream { continuation in
            let task = Task { [connections, dialects, hear] in
                for await event in connections {
                    if let translated = Self.translate(event, dialects, hear) { continuation.yield(translated) }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static func translate(_ event: ServerEvent, _ dialects: [any HookDialect], _ hear: (Data) -> Void) -> RequestEvent? {
        switch event {
        case .closed(let id): return .closed(RequestID(id))
        case .received(let connection, let message):
            guard SmallList.isOne(message), let envelope = try? Envelope(decoding: message) else {
                connection.close()
                hear(message)
                return nil
            }
            // Not from our hook, or from another version of it.
            guard let dialect = dialects.first(where: { $0.agent == envelope.labels[agentLabel] }) else {
                connection.close()
                return nil
            }
            guard let input = dialect.read(envelope) else {
                connection.close()
                return nil
            }
            return .arrived(IncomingRequest(
                id: RequestID(connection.id), request: input.request, obstacle: input.obstacle, patience: patience(told: envelope.labels[patienceLabel]) ?? dialect.patience,
                reply: HookReplyChannel(connection: connection, wording: input.wording, sent: input.sent)
            ))
        }
    }

    /// `nil` for nothing told, and for what no hook of ours says: more than an hour is not for a card.
    static func patience(told: String?) -> Duration? {
        guard let seconds = told.flatMap(Int.init), (60...3600).contains(seconds) else { return nil }
        return .seconds(seconds) - margin
    }
}

struct HookReplyChannel: ReplyChannel {
    let connection: any Connection
    let wording: any AnswerWording
    var sent: @Sendable (Answer) -> Void = { _ in }

    func send(_ answer: Answer) async -> Delivery {
        guard let bytes = wording.bytes(for: answer) else {
            release()
            return .gone
        }
        switch await connection.reply(bytes) {
        case .complete:
            sent(answer)
            return .sent
        case .partial: return .uncertain
        case .nothing: return .gone
        }
    }

    func release() { connection.close() }
}
