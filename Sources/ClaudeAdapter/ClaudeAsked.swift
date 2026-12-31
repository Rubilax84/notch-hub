import Core
import HookRequests

/// What Claude asks for by one of its tools, whether that can be answered here, and how.
struct ClaudeAsked {
    /// They want more than a yes or a no.
    private static let questions: Set = ["AskUserQuestion", "ExitPlanMode"]
    /// Only these have been seen to take leave for a tool from a hook as they should: docs/architecture.md, step 1.
    private static let provenClients: Set = ["cli", "claude-desktop"]
    /// And only this one an option or a yes to a plan.
    private static let provenForQuestions = "cli"

    let ask: Ask
    let obstacle: NoticeReason?
    var wording: any AnswerWording = YesOrNo()

    /// `fields` are all that the hook was told, `input` what of them the tool is given: `nil` when they are not understood.
    /// `modeBefore` is how the session worked before it planned.
    init(_ tool: String?, _ input: [String: JSONValue]?, of fields: [String: JSONValue], client: String?, links: Links, modeBefore: () -> WorkMode?) {
        let isQuestion = tool.map(Self.questions.contains) == true
        // Neither a helper nor a server has been seen to ask one.
        if isQuestion, let tool, let input, client == Self.provenForQuestions, fields["agent_id"] == nil, fields["mcp_server"] == nil {
            if tool == "AskUserQuestion", let asked = ClaudeQuestions(input) {
                (ask, obstacle, wording) = (.questions(asked.questions), nil, asked)
                return
            }
            if tool == "ExitPlanMode", let asked = ClaudePlan(input, before: modeBefore) {
                (ask, obstacle, wording) = (.plan(asked.plan), nil, asked)
                return
            }
        }
        var parts: [PermissionRequest.Part]?
        if let tool, let input {
            parts = ToolInput(tool: tool, fields: input, links: links, folder: fields["cwd"]?.string).parts
            // A server's name can be made up; where it comes from cannot.
            if let server = fields["mcp_server"]?.written { parts?.append(.init(field: "mcp_server", server)) }
        }
        ask = .leave(parts ?? [])
        obstacle = if isQuestion {
            .needsMoreThanYesOrNo
        } else if parts == nil {
            .unreadable
        } else if !Self.provenClients.contains(client ?? "") {
            .unprovenClient
        } else {
            nil
        }
    }
}
