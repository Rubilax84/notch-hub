/// The words of a text without the emoji before and after them and the space beside those. One among the words stays: without it a
/// sentence could say something else. Digits and signs that are text on their own (1, #, ©, →, ✓) stay unless they are drawn as emoji.
public struct BareWords {
    /// Empty when there was nothing but emoji.
    public let text: String
    /// The first of the emoji that stood before the words.
    public let opening: Character?

    public init(_ whole: String) {
        let (rest, opening) = Self.withoutLeading(Array(whole)[...])
        let (words, _) = Self.withoutLeading(ArraySlice(rest.reversed()))
        text = String(words.reversed())
        self.opening = opening
    }

    private static func withoutLeading(_ characters: ArraySlice<Character>) -> (ArraySlice<Character>, Character?) {
        var rest = characters, first: Character?
        while let place = rest.firstIndex(where: { !$0.isWhitespace }), rest[place].isEmoji {
            first = first ?? rest[place]
            rest = rest[(place + 1)...]
        }
        return (first == nil ? rest : rest.drop(while: \.isWhitespace), first)
    }
}

private extension Character {
    /// Drawn as an emoji, and nothing in it that is not a part of one: what is hidden in it has to be spelled out, not taken away.
    var isEmoji: Bool {
        let scalars = unicodeScalars
        guard scalars.allSatisfy({ $0.properties.isEmoji || $0 == "\u{FE0F}" || $0 == "\u{200D}" || $0 == "\u{20E3}" }), Prose(String(self)).hidesNothing else { return false }
        return scalars.contains { $0.properties.isEmojiPresentation || $0 == "\u{FE0F}" || $0 == "\u{20E3}" }
    }
}
