import Core
import Foundation

/// What Claude Code and Codex read from a PermissionRequest hook: both want the same.
enum HookAnswer {
    static func bytes(for decision: Decision) -> Data {
        let words = switch decision {
        case .allow: #"{"behavior":"allow"}"#
        case .deny: #"{"behavior":"deny","message":"The user denied this in Notch Hub."}"#
        }
        return Data(#"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":\#(words)}}"#.utf8)
    }
}
