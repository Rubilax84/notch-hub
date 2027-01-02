/// The name of a session as it may stand in a message on the phone. Its user or the agent has given it.
public struct SessionName: Equatable, Sendable {
    public let words: String

    /// As the list has it.
    public init?(shown: String) {
        guard let words = PlainWords.name.of(shown: shown) else { return nil }
        self.words = words
    }
}
