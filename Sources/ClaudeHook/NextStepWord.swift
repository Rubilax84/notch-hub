import Foundation
import Transport

/// The question the Claude app shows at the end of a turn: what Claude hands to `mcp__ccd_turn__wrap_up`, a tool of the app.
/// The question and whose it is; all the rest stays here, the answers it offers and the recap too. `Sources/ClaudeAdapter/ClaudeNextStep.swift` reads it.
struct NextStepWord: Equatable {
    static let tool = "mcp__ccd_turn__wrap_up"
    /// In characters. Nothing longer has room in the hub.
    static let longest = 300

    private struct Told: Decodable {
        struct Input: Decodable { let ask: String? }

        let hook_event_name: String, session_id: String, tool_name: String
        let tool_input: Input
        /// Of a helper of the session: the user is not asked by it.
        let agent_id: String?
    }

    /// Not called `session_id`: an app of before would take it for a turn that was stopped.
    private struct Left: Encodable { let asked_in: String, question: String }

    let message: Data

    /// `nil` for whatever is no such question of a session itself.
    init?(_ input: Data) {
        guard let told = try? JSONDecoder().decode(Told.self, from: input), told.hook_event_name == "PostToolUse", told.tool_name == Self.tool, told.agent_id == nil,
              told.session_id.wholeMatch(of: /[A-Za-z0-9_-]{1,100}/) != nil, let ask = told.tool_input.ask, !ask.isEmpty else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let message = try? encoder.encode(Left(asked_in: told.session_id, question: String(ask.prefix(Self.longest)))) else { return nil }
        self.message = message
    }
}
