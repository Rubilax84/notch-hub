import HookRequests
import Transport

/// Claude Code's permission requests. Its own dialog stands beside the card.
public struct ClaudeDialect: HookDialect {
    public let agent: String? = nil
    public let patience: Duration? = nil
    public init() {}

    public func read(_ envelope: Envelope) -> HookRequest {
        ClaudeHookInput(envelope.body, client: envelope.labels["CLAUDE_CODE_ENTRYPOINT"], configFolder: envelope.labels["CLAUDE_CONFIG_DIR"]).read
    }
}
