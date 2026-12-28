import Core
import Foundation
import VisibleText

/// What Claude Code hands to a PermissionRequest hook, turned into a request to show.
/// What is not understood to the last field becomes a notice.
struct ClaudeHookInput {
    /// More than this nobody reads through before pressing a button.
    static let textLimit = 65_536
    /// They want a choice or a text back.
    private static let questions: Set = ["AskUserQuestion", "ExitPlanMode"]
    /// Only these have been seen to take an answer from a hook as they should: docs/architecture.md, step 1.
    private static let provenClients: Set = ["cli", "claude-desktop"]

    let request: PermissionRequest
    let obstacle: NoticeReason?

    init(_ json: Data, client: String?, configFolder: String?, home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        let fields = JSONValue(parsing: json)?.object ?? [:]
        let tool = fields["tool_name"]?.string
        let session = fields["session_id"]?.string
        let folder = fields["cwd"]?.string?.folder(from: home)?.visibleInLine
        let isRequest = fields["hook_event_name"]?.string == "PermissionRequest"

        var parts: [PermissionRequest.Part]?
        if isRequest, session != nil, folder != nil, let tool, let input = fields["tool_input"]?.object {
            parts = ToolInput(tool: tool, fields: input).parts
            // A server's name can be made up; where it comes from cannot.
            if let server = fields["mcp_server"]?.written { parts?.append(.init(label: "mcp_server", text: server.visible)) }
        }
        // The card shows the tool and the folder in full as well.
        let length = ([tool, folder].compactMap(\.self) + (parts ?? []).flatMap { [$0.label, $0.text] }).reduce(0) { $0 + $1.utf8.count }

        obstacle = if isRequest, let tool, Self.questions.contains(tool) {
            .needsMoreThanYesOrNo
        } else if parts == nil {
            .unreadable
        } else if length > Self.textLimit {
            .tooLong
        } else if !Self.provenClients.contains(client ?? "") {
            .unprovenClient
        } else {
            nil
        }
        request = PermissionRequest(
            source: .claude,
            sessionID: session,
            agentID: fields["agent_id"]?.string?.visibleInLine,
            profile: configFolder.flatMap(ClaudeConfigFolders(home: home).profile)?.visibleInLine,
            folder: folder,
            tool: tool?.visibleInLine,
            parts: length > Self.textLimit ? [] : parts ?? []
        )
    }
}

private extension String {
    /// A folder as it is usually written, with `~` for the home folder. `nil` for a path that does not say where it begins.
    func folder(from home: URL) -> String? {
        guard hasPrefix("/") else { return nil }
        var home = home.path(percentEncoded: false)
        if home.hasSuffix("/") { home.removeLast() }
        return self == home || hasPrefix(home + "/") ? "~" + dropFirst(home.count) : self
    }
}
