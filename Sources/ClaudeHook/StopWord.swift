import Foundation
import Transport

/// A turn of Claude that has ended by an error, in as many words as the hub needs: whose it was, and Claude's one word for the error.
/// All the rest stays here, above all what was said. `Sources/ClaudeAdapter/ClaudeStop.swift` reads it.
struct StopWord: Equatable {
    /// The app takes it in or it does not: nobody waits to hear more.
    static let limits = SocketClient.Limits(reply: .zero)

    private struct Told: Decodable {
        let hook_event_name: String, session_id: String
        let error: String?
        /// Of a helper of the session: that goes on without it.
        let agent_id: String?
    }

    let message: Data

    /// `nil` for whatever is no such end of a session's own turn.
    init?(_ input: Data) {
        guard let told = try? JSONDecoder().decode(Told.self, from: input), told.hook_event_name == "StopFailure", told.agent_id == nil,
              told.session_id.wholeMatch(of: /[A-Za-z0-9_-]{1,100}/) != nil else { return nil }
        // A text in the place of the word is not passed on.
        let error = told.error.flatMap { $0.wholeMatch(of: /[a-z0-9_]{1,40}/) == nil ? nil : $0 }
        message = Data((#"{"session_id":"\#(told.session_id)""# + (error.map { #","error":"\#($0)""# } ?? "") + "}").utf8)
    }

    /// Unlike a request it is in no `Envelope`, so an app that does not know it takes it for nothing. Returns as soon as it is read, or at once where nobody listens.
    func send(to folder: SocketFolder, requirementFile: URL) {
        guard let requirement = CodeRequirement(contentsOf: requirementFile) else { return }
        _ = try? SocketClient(in: folder, trusting: requirement, limits: Self.limits).ask(message)
    }
}
