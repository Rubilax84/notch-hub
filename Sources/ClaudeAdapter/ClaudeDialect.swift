import Core
import Foundation
import HookRequests
import Transport

/// Claude Code's permission requests, on this Mac or on another computer. Its own dialog stands beside the card.
public struct ClaudeDialect: HookDialect {
    public let agent: String? = nil
    public let patience: Duration? = nil
    private let source: AgentSource
    private let home: URL
    private let links: Links

    /// `home` is the home folder on the computer of `source`, and `links` are those there.
    public init(source: AgentSource = .claude, home: URL = FileManager.default.homeDirectoryForCurrentUser, links: Links = .ofThisMac()) {
        self.source = source
        self.home = home
        self.links = links
    }

    public func read(_ envelope: Envelope) -> HookRequest {
        ClaudeHookInput(
            envelope.body, client: envelope.labels["CLAUDE_CODE_ENTRYPOINT"], configFolder: envelope.labels["CLAUDE_CONFIG_DIR"], source: source, home: home, links: links.told(by: envelope.labels)
        ).read
    }
}
