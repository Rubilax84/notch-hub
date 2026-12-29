import Core
import Foundation

/// How the answers to one request are written for the agent that made it. It is made with the request, out of what that said itself.
public protocol AnswerWording: Sendable {
    /// `nil` for what is no answer to this request: then nothing is sent.
    func bytes(for answer: Answer) -> Data?
}

/// What Claude Code and Codex read from a PermissionRequest hook: both want the same.
public enum HookAnswer {
    /// `decision` is JSON.
    public static func bytes(decision: String) -> Data {
        Data(#"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":\#(decision)}}"#.utf8)
    }
}

/// Leave to use a tool, or none.
public struct YesOrNo: AnswerWording {
    public init() {}

    public func bytes(for answer: Answer) -> Data? {
        switch answer {
        case .allow: HookAnswer.bytes(decision: #"{"behavior":"allow"}"#)
        case .deny: HookAnswer.bytes(decision: #"{"behavior":"deny","message":"The user denied this in Notch Hub."}"#)
        case .chosen, .approvePlan, .keepPlanning: nil
        }
    }
}
