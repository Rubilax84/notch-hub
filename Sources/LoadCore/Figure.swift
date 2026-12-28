/// One figure of the gauge. A figure that cannot be told is said to be so; it is never guessed.
public enum Figure<Value: Equatable & Sendable>: Equatable, Sendable {
    /// This Mac, or this version of macOS, does not tell it.
    case missing
    /// It will be told: it is a change between two samples, and there is only one yet.
    case pending
    case known(Value)

    public var value: Value? { if case .known(let value) = self { value } else { nil } }

    /// While it is not told yet, what was told last.
    func filled(from last: Self) -> Self { self == .pending && last != .missing ? last : self }
}
