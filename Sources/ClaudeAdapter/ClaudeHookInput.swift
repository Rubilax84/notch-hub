import Core
import Foundation
import HookRequests
import VisibleText

/// What Claude Code hands to a PermissionRequest hook, turned into a request to show.
/// What is not understood to the last field becomes a notice.
struct ClaudeHookInput {
    /// They want a choice or a text back.
    private static let questions: Set = ["AskUserQuestion", "ExitPlanMode"]
    /// Only these have been seen to take an answer from a hook as they should: docs/architecture.md, step 1.
    private static let provenClients: Set = ["cli", "claude-desktop"]

    let read: HookRequest
    var request: PermissionRequest { read.request }
    var obstacle: NoticeReason? { read.obstacle }

    init(
        _ json: Data, client: String?, configFolder: String?, source: AgentSource = .claude, home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) {
        let fields = JSONValue(parsing: json)?.object ?? [:]
        let tool = fields["tool_name"]?.string
        let session = fields["session_id"]?.string
        let folder = fields["cwd"]?.string?.folder(from: home)?.visibleInLine
        let isRequest = fields["hook_event_name"]?.string == "PermissionRequest"

        var parts: [PermissionRequest.Part]?
        if isRequest, session != nil, folder != nil, let tool, let input = fields["tool_input"]?.object {
            parts = ToolInput(tool: tool, fields: input).parts
            // A server's name can be made up; where it comes from cannot.
            if let server = fields["mcp_server"]?.written { parts?.append(.init(field: "mcp_server", server)) }
        }
        let obstacle: NoticeReason? = if isRequest, let tool, Self.questions.contains(tool) {
            .needsMoreThanYesOrNo
        } else if parts == nil {
            .unreadable
        } else if !Self.provenClients.contains(client ?? "") {
            .unprovenClient
        } else {
            nil
        }
        read = HookRequest(PermissionRequest(
            source: source,
            sessionID: session,
            agentID: fields["agent_id"]?.string?.visibleInLine,
            profile: configFolder.flatMap(ClaudeConfigFolders(home: home).profile)?.visibleInLine,
            folder: folder,
            tool: tool?.visibleInLine,
            parts: parts ?? []
        ), obstacle: obstacle)
    }
}
