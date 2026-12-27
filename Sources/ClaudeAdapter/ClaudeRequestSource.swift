import Core
import Foundation
import Transport

/// Claude Code's permission requests, as `notch-hook` brings them.
public struct ClaudeRequestSource: RequestSource {
    private let connections: AsyncStream<ServerEvent>

    /// `connections` has one reader, so `events()` is for one call.
    public init(connections: AsyncStream<ServerEvent>) {
        self.connections = connections
    }

    public func events() -> AsyncStream<RequestEvent> {
        AsyncStream { continuation in
            let task = Task { [connections] in
                for await event in connections {
                    if let translated = Self.translate(event) { continuation.yield(translated) }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static func translate(_ event: ServerEvent) -> RequestEvent? {
        switch event {
        case .closed(let id): return .closed(RequestID(id))
        case .received(let connection, let message):
            // Not from our hook, or from another version of it.
            guard let envelope = try? Envelope(decoding: message) else {
                connection.close()
                return nil
            }
            let input = ClaudeHookInput(
                envelope.body, client: envelope.labels["CLAUDE_CODE_ENTRYPOINT"], configFolder: envelope.labels["CLAUDE_CONFIG_DIR"]
            )
            return .arrived(IncomingRequest(
                id: RequestID(connection.id), request: input.request, obstacle: input.obstacle, reply: ClaudeReplyChannel(connection: connection)
            ))
        }
    }
}

struct ClaudeReplyChannel: ReplyChannel {
    let connection: any Connection

    func send(_ decision: Decision) async -> Delivery {
        switch await connection.reply(ClaudeHookOutput.bytes(for: decision)) {
        case .complete: .sent
        case .partial: .uncertain
        case .nothing: .gone
        }
    }

    func release() { connection.close() }
}
