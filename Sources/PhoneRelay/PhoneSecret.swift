/// By which the relay knows this Mac: 43 signs of base64url. Whoever has it can have our sentences sent to the linked chat. It is never written
/// anywhere but into its file and its header, so whatever describes a value says nothing of it.
public struct PhoneSecret: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    let text: String

    /// `nil` for what the relay has not made.
    init?(_ text: String) {
        guard text.wholeMatch(of: /[A-Za-z0-9_\-]{43}/) != nil else { return nil }
        self.text = text
    }

    public var description: String { "a secret" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: []) }
}
