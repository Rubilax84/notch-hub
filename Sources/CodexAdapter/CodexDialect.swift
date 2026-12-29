import Core
import Foundation
import HookRequests
import Transport
import VisibleText

/// Codex's permission requests, on this Mac or on another computer.
public struct CodexDialect: HookDialect {
    public let agent: String? = "codex"
    /// Codex 0.180 asks in its own window only once the hook has ended, and says nothing there until then.
    public let patience: Duration? = .seconds(20)
    private let source: AgentSource
    private let home: URL

    /// `home` is the home folder on the computer of `source`.
    public init(source: AgentSource = .codex, home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.source = source
        self.home = home
    }

    public func read(_ envelope: Envelope) -> HookRequest { CodexHookInput(envelope.body, source: source, home: home).read }
}

/// What Codex hands to a PermissionRequest hook, turned into a request to show. Only what it is known to tell in full can be answered.
struct CodexHookInput {
    let read: HookRequest

    init(_ json: Data, source: AgentSource = .codex, home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        let fields = JSONValue(parsing: json)?.object ?? [:]
        let tool = fields["tool_name"]?.string, session = fields["session_id"]?.string
        let folder = fields["cwd"]?.string?.folder(from: home)?.visibleInLine // where the command runs, also when that is not the session's

        var asked = Asked.unreadable
        if fields["hook_event_name"]?.string == "PermissionRequest", session != nil, folder != nil, let tool, let input = fields["tool_input"]?.object {
            asked = Asked(tool, input)
        }
        read = HookRequest(PermissionRequest(
            source: source, sessionID: session, agentID: fields["agent_id"]?.string?.visibleInLine, folder: folder, tool: tool?.visibleInLine, parts: asked.parts
        ), obstacle: asked.obstacle)
    }
}

/// What is asked for, word for word.
private struct Asked {
    static let unreadable = Asked(parts: [], obstacle: .unreadable)

    let parts: [PermissionRequest.Part]
    let obstacle: NoticeReason?

    private init(parts: [PermissionRequest.Part], obstacle: NoticeReason?) { (self.parts, self.obstacle) = (parts, obstacle) }

    init(_ tool: String, _ input: [String: JSONValue]) {
        switch tool {
        case "Bash":
            // Codex can also be asked to run a command with more rights, such as the network or a folder to write to. Its own dialog names
            // them, the hook is not told. Only a request to run outside the sandbox altogether says so here.
            let isWhole = input["sandbox_permissions"] == .string("require_escalated")
            self.init(main: "command", of: input, besides: isWhole ? ["sandbox_permissions"] : [], says: isWhole ? [.init(field: "sandbox", "Runs outside Codex’s sandbox")] : [])
            if !isWhole, obstacle == nil { self.init(parts: parts, obstacle: .notAllTold) }
        case "apply_patch":
            self.init(main: "command", as: "changes", of: input)
        case _ where tool.hasPrefix("mcp__"):
            guard let text = JSONValue.object(input).written else { self = .unreadable; return }
            self.init(parts: [.init(field: "input", text)], obstacle: nil)
        default:
            self.init(parts: [], obstacle: .notAllTold)
        }
    }

    /// `name` as plain text, then `says`, and every other field that is not put into words there.
    private init(main name: String, as label: String? = nil, of input: [String: JSONValue], besides worded: Set<String> = [], says: [PermissionRequest.Part] = []) {
        guard let text = input[name]?.string, !text.isEmpty else { self = .unreadable; return }
        var parts = [PermissionRequest.Part(field: label ?? name, text)] + says
        for other in input.keys.sorted() where other != name && !worded.contains(other) {
            guard let value = input[other], let text = value.string ?? value.written else { self = .unreadable; return }
            parts.append(.init(field: other, text))
        }
        self.init(parts: parts, obstacle: nil)
    }
}
