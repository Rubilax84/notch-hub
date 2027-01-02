/// What an agent asks, in its own words, as it may stand in a message on the phone.
public struct AskedQuestion: Equatable, Sendable {
    public let words: String

    /// As the hub shows it.
    public init?(shown: String) {
        guard let words = PlainWords.question.of(shown: shown) else { return nil }
        self.words = words
    }
}
