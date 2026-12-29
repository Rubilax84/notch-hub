import Core
import Foundation
import Transport

/// Permission requests, as `notch-hook` brings them from the agents that have it.
public struct HookRequestSource: RequestSource {
    /// The label that names the agent. Left out by the hook where nobody has told it.
    static let agentLabel = "NOTCH_AGENT"

    private let connections: AsyncStream<ServerEvent>
    private let dialects: [any HookDialect]

    /// `connections` has one reader, so `events()` is for one call.
    public init(connections: AsyncStream<ServerEvent>, dialects: [any HookDialect]) {
        self.connections = connections
        self.dialects = dialects
    }

    public func events() -> AsyncStream<RequestEvent> {
        AsyncStream { continuation in
            let task = Task { [connections, dialects] in
                for await event in connections {
                    if let translated = Self.translate(event, dialects) { continuation.yield(translated) }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static func translate(_ event: ServerEvent, _ dialects: [any HookDialect]) -> RequestEvent? {
        switch event {
        case .closed(let id): return .closed(RequestID(id))
        case .received(let connection, let message):
            // Not from our hook, or from another version of it.
            guard let envelope = try? Envelope(decoding: message), let dialect = dialects.first(where: { $0.agent == envelope.labels[agentLabel] }) else {
                connection.close()
                return nil
            }
            let input = dialect.read(envelope)
            return .arrived(IncomingRequest(
                id: RequestID(connection.id), request: input.request, obstacle: input.obstacle, patience: dialect.patience,
                reply: HookReplyChannel(connection: connection, wording: input.wording)
            ))
        }
    }
}

struct HookReplyChannel: ReplyChannel {
    let connection: any Connection
    let wording: any AnswerWording

    func send(_ answer: Answer) async -> Delivery {
        guard let bytes = wording.bytes(for: answer) else {
            release()
            return .gone
        }
        return switch await connection.reply(bytes) {
        case .complete: .sent
        case .partial: .uncertain
        case .nothing: .gone
        }
    }

    func release() { connection.close() }
}
