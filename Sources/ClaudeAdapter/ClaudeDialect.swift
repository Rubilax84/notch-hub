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
    private let modes: ClaudeModes

    /// `home` is the home folder on the computer of `source`, `links` are those there, and `modes` what its hooks have told of the sessions.
    public init(source: AgentSource = .claude, home: URL = FileManager.default.homeDirectoryForCurrentUser, links: Links = .ofThisMac(), modes: ClaudeModes = ClaudeModes()) {
        self.source = source
        self.home = home
        self.links = links
        self.modes = modes
    }

    public func read(_ envelope: Envelope) -> HookRequest? {
        ClaudeHookInput(
            envelope.body, client: envelope.labels["CLAUDE_CODE_ENTRYPOINT"], configFolder: envelope.labels["CLAUDE_CONFIG_DIR"], source: source, home: home, links: links.told(by: envelope.labels), modes: modes
        ).read
    }
}
