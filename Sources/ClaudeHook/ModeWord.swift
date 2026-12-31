import Foundation

/// How a session of Claude works, at a word of the user and at the end of a turn: whose it is, and Claude's one word for the mode.
/// All the rest stays here, above all what was said. `Sources/ClaudeAdapter/ClaudeModes.swift` reads it.
struct ModeWord: Equatable {
    /// Claude has no event for a change of the mode, so it is told when a mode has been worked in.
    private static let events: Set = ["UserPromptSubmit", "Stop"]
    /// What was before it is wanted, so of this nothing is told.
    private static let planning = "plan"

    private struct Told: Decodable {
        let hook_event_name: String, session_id: String, permission_mode: String
        /// Of a helper of the session, which may work in a mode of its own.
        let agent_id: String?
    }

    let message: Data

    /// `nil` for whatever is no such word of a session itself.
    init?(_ input: Data) {
        guard let told = try? JSONDecoder().decode(Told.self, from: input), Self.events.contains(told.hook_event_name), told.agent_id == nil, told.session_id.isSessionID,
              told.permission_mode != Self.planning, told.permission_mode.wholeMatch(of: /[A-Za-z]{1,40}/) != nil else { return nil }
        // Not called `session_id`: an app of before would take it for a turn that was stopped.
        message = Data(#"{"worked_in":"\#(told.session_id)","mode":"\#(told.permission_mode)"}"#.utf8)
    }
}
