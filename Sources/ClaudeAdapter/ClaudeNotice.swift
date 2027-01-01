import Foundation
import HookRequests

/// What a hook of Claude only tells, read once for all that it may be: a `TurnStop`, a `NextStep` or a `ModeSeen`.
public struct ClaudeNotice {
    /// Room for a question of 300 signs, and much more than an id and a word take. Any program of the user can say something here.
    static let longest = 8192

    private let fields: [String: JSONValue]

    public init?(_ message: Data) {
        guard message.count <= Self.longest, let fields = JSONValue(parsing: message)?.object else { return nil }
        self.fields = fields
    }

    func text(_ name: String) -> String? { fields[name]?.string }

    /// Whose it is. Each kind has a name of its own for that, by which it is known.
    func session(_ name: String) -> String? { text(name).flatMap { $0.isSessionID ? $0 : nil } }
}
