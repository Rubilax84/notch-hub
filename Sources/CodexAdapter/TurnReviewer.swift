import Foundation
import HookRequests
import SystemWatch

/// Who answers what a turn of Codex asks leave for: the user, or a reviewer of Codex's own ("Approve for me"). Its hook does not say (0.180), but the record
/// of the session does, in a line that each turn begins with. That line holds for the whole turn, whatever is chosen meanwhile.
///
/// The record is undocumented, and this never allows or denies anything: it only tells whether anybody here has to be asked.
public enum TurnReviewer {
    private struct Context {
        var turn: String?
        var reviewer: String?
    }

    private static let mark = Data(#""turn_context""#.utf8)

    /// Only what is known for certain. With any doubt the user is asked.
    @Sendable public static func isCodex(record path: String, turn: String) -> Bool {
        guard let last = LinesFromTheEnd(of: path)?.last(with: mark, context) else { return false }
        return last.turn == turn && last.reviewer == "auto_review"
    }

    /// `nil` for a line of another kind: what a tool was given may look like this one. One that cannot be read may be this one, and says nothing.
    private static func context(of line: Data) -> Context? {
        guard let fields = JSONValue(parsing: line)?.object else { return Context() }
        guard fields["type"]?.string == "turn_context" else { return nil }
        let payload = fields["payload"]?.object
        return Context(turn: payload?["turn_id"]?.string, reviewer: payload?["approvals_reviewer"]?.string)
    }
}
