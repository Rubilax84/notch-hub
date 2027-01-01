import SpokenWords

/// Makes one thing to say of all that is to be said at one time.
enum Utterance {
    /// Two that have no more letters than this together are both said.
    static let short = 90
    static let example = "This is how it sounds. Claude has a question, in web shop."

    /// What matters most comes first. `nil` when there is nothing.
    static func text(_ all: [(phrase: SpokenPhrase, crowd: Spoken.Crowd?)], withNames: Bool) -> String? {
        let texts = all.map { $0.phrase.text(withNames: withNames) }
        guard let first = texts.first else { return nil }
        if texts.count == 1 { return first }
        if texts.count == 2, texts[0] != texts[1], first.count + texts[1].count <= short { return texts.joined(separator: " ") }
        return "\(first) \(rest(all.dropFirst().map(\.crowd)))"
    }

    private static func rest(_ crowds: [Spoken.Crowd?]) -> String {
        let number = word(crowds.count), isOne = crowds.count == 1
        if let crowd = crowds.first ?? nil, crowds.allSatisfy({ $0 == crowd }) { return "And \(number) more \(isOne ? crowd.one : crowd.many)." }
        return "And \(number) more \(isOne ? "thing" : "things")."
    }

    private static func word(_ number: Int) -> String {
        let words = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]
        return words.indices.contains(number - 1) ? words[number - 1] : "\(number)"
    }
}
