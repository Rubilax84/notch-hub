import Core
import Foundation
import HookRequests
import VisibleText

/// What Claude Code hands to a PermissionRequest hook, turned into a request to show.
/// What is not understood to the last field becomes a notice.
struct ClaudeHookInput {
    let read: HookRequest
    var request: PermissionRequest { read.request }
    var obstacle: NoticeReason? { read.obstacle }

    init(
        _ json: Data, client: String?, configFolder: String?, source: AgentSource = .claude, home: URL = FileManager.default.homeDirectoryForCurrentUser,
        links: Links = .ofThisMac(), modes: ClaudeModes = ClaudeModes()
    ) {
        let fields = JSONValue(parsing: json)?.object ?? [:]
        let tool = fields["tool_name"]?.string
        let session = fields["session_id"]?.string
        let folder = fields["cwd"]?.string?.folder(from: home)?.visibleInLine
        let isRequest = fields["hook_event_name"]?.string == "PermissionRequest"

        let input = isRequest && session != nil && folder != nil ? fields["tool_input"]?.object : nil
        let asked = ClaudeAsked(isRequest ? tool : nil, input, of: fields, client: client, links: links) {
            // What was told last counts, also where that mode is not offered here.
            if let session, let told = modes.last(of: SessionID(source: source, value: session)) { return told.mode }
            return links.isOfThisMac ? ModeBeforePlan(record: fields["transcript_path"]?.string).mode : nil
        }
        read = HookRequest(PermissionRequest(
            source: source,
            sessionID: session,
            agentID: fields["agent_id"]?.string?.visibleInLine,
            profile: configFolder.flatMap(ClaudeConfigFolders(home: home).profile)?.visibleInLine,
            folder: folder,
            tool: tool?.visibleInLine,
            ask: asked.ask
        ), obstacle: asked.obstacle, wording: asked.wording) { answer in
            // Claude goes on in it, and its hooks tell of that only at the end of the turn. Whatever they say later counts.
            guard case .approvePlan(let mode) = answer, let session, session.isSessionID else { return }
            modes.tell(ModeSeen(session: SessionID(source: source, value: session), mode: mode))
        }
    }
}
