import Foundation

/// A turn of Claude that was broken off: whose it was, and whether the user did it. All the rest stays here, the reason among it.
/// `Sources/ClaudeAdapter/ClaudeStop.swift` reads it.
struct InterruptWord: Equatable {
    private struct Told: Decodable {
        let hook_event_name: String, session_id: String
        let source: Source?
        /// Of a helper of the session: that goes on without it.
        let agent_id: String?
    }

    /// Claude says "user", "session" or "system". Whatever else stands there is not the user.
    private struct Source: Decodable {
        let isUser: Bool
        init(from decoder: any Decoder) throws { isUser = (try? decoder.singleValueContainer().decode(String.self)) == "user" }
    }

    let message: Data

    /// `nil` for whatever is no such end of a session's own turn.
    init?(_ input: Data) {
        guard let told = try? JSONDecoder().decode(Told.self, from: input), told.hook_event_name == "Interrupt", told.agent_id == nil,
              told.session_id.isSessionID else { return nil }
        // Not called `session_id`: an app of before would take it for a turn that an error has stopped.
        message = Data(#"{"interrupted_in":"\#(told.session_id)","by":"\#(told.source?.isUser == true ? "user" : "other")"}"#.utf8)
    }
}
