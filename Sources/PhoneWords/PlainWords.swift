import Foundation

/// What a user or an agent has written, as it may stand in a message on the phone: a name, or a question.
///
/// In any language. What could be tapped, or be taken for more than words, is taken out: there is
/// no sign of a link, a mention, a command or markup, a dot joins no two words, and long numbers, long words and what looks like a key become "…".
/// The relay holds it to the same rule once more, step by step: relay/src/plainWords.ts. Signs are counted as Unicode scalars, for it cannot count
/// as Swift does.
struct PlainWords {
    static let name = PlainWords(mostRead: 200, mostSigns: 40), question = PlainWords(mostRead: 600, mostSigns: 200)
    private static let longestWord = 24

    let mostRead: Int
    let mostSigns: Int

    /// `shown` is the text as the hub has it, where a sign that is not seen or passes for another stands by its number: `⟨U+2013⟩`. Here it counts as
    /// the sign it is.
    func of(shown: String) -> String? {
        // No sign takes more than ten to be spelled out, so what is left out here would not be read.
        of(Steps.spelled.apply(to: String(shown.unicodeScalars.prefix(mostRead * 10 + 1))))
    }

    /// `nil` if nothing of it can be read.
    func of(_ text: String) -> String? {
        var begun = text.unicodeScalars.prefix(mostRead)
        // Of a longer one the last word is left out: cut through, a key would not look like one.
        if begun.endIndex < text.unicodeScalars.endIndex { while let last = begun.last, last != " " { begun.removeLast() } }
        let clean = [Steps.strange, Steps.looseMark, Steps.looseApostrophe].reduce(String(begun)) { $1.apply(to: $0) }
        let plain = Self.words(of: clean).map { Self.isHidden($0) ? "…" : $0 }.joined(separator: " ")
        let whole = [Steps.dots, Steps.dot, Steps.number, Steps.gaps].reduce(plain) { $1.apply(to: $0) }
        let short = cut(Self.words(of: whole))
        guard short.unicodeScalars.contains(where: \.isLetter) else { return nil }
        return short
    }

    /// By the space alone. To Swift one with a mark behind it, or a letter that Thai hangs on it, is another sign.
    private static func words(of text: String) -> [String] { text.unicodeScalars.split(separator: " ").map { String($0) } }

    /// Words that hyphens join count one by one, but not with a digit among them, as in a key.
    private static func parts(of word: String) -> [String] {
        word.unicodeScalars.contains(where: \.isDigit) ? [word] : word.unicodeScalars.split(separator: "-", omittingEmptySubsequences: false).map { String($0) }
    }

    /// Too long for a word, or like a key: letters and digits by turns. "k8s" and "mp4box" are none, as in `SpokenName`.
    private static func isHidden(_ word: String) -> Bool {
        if parts(of: word).contains(where: { $0.unicodeScalars.count { $0 != "…" } > longestWord }) { return true }
        return word.unicodeScalars.split { !$0.isLetter && !$0.isMark && !$0.isDigit }.contains { part in
            let kinds = part.map(\.isDigit), runs = 1 + zip(kinds, kinds.dropFirst()).count { $0 != $1 }
            return runs > 3 || runs == 3 && kinds.count > 12
        }
    }

    /// At the end of a word or at a hyphen, so never inside of a sign that is made of several.
    private func cut(_ words: [String]) -> String {
        let whole = words.joined(separator: " ")
        if whole.unicodeScalars.count <= mostSigns { return whole }
        var short = ""
        for (join, part) in words.enumerated().flatMap({ place, word in Self.parts(of: word).enumerated().map { ($0 > 0 ? "-" : place > 0 ? " " : "", $1) } }) {
            let longer = short + join + part
            if longer.unicodeScalars.count >= mostSigns { break }
            short = longer
        }
        return Steps.ending.apply(to: short) + "…"
    }
}

/// What is done to a name, one after the other. The patterns are those of the relay.
private enum Steps {
    /// "⟨U+2013⟩".
    static let spelled = Step(#"\u27E8U\+([0-9A-F]{4,6})\u27E9"#) { $0.flatMap { UInt32($0, radix: 16) }.flatMap(Unicode.Scalar.init).map { String($0) } ?? " " }
    /// All but letters, marks, digits, spaces and a few signs; of those too what encloses others or is not seen. The colon of a time such as 10:30 is kept.
    static let strange = Step(#"((?<![\p{L}\p{M}\p{Nd}.:])(?:[01]?[0-9]|2[0-3]):[0-5][0-9](?![\p{L}\p{M}\p{Nd}:]|\.[\p{L}\p{M}\p{Nd}]))|[^\p{L}\p{M}\p{Nd} .,;!?'’()\-–—\&%+…]|[\p{Me}\p{DI}]"#, " ")
    /// One that stands on nothing, or is more than the fourth on a letter. Burmese needs four.
    static let looseMark = Step(#"(?<![\p{L}\p{Nd}]\p{M}{0,3})\p{M}"#, " ")
    /// One that is not inside of a word: it would be a quote.
    static let looseApostrophe = Step(#"(?<!\p{L}\p{M}{0,4})['’]|['’](?!\p{L})"#, " ")
    static let dots = Step(#"\.{2,}"#, "…")
    /// Kept in a short number of a version, of which an address has more parts, in two or three single letters such as "e.g.", for no domain ends with one
    /// letter, and at the end of a word.
    static let dot = Step(#"((?<![\p{L}\p{M}\p{Nd}.])[vV]?[0-9]{1,2}\.[0-9]{1,2}(?:\.[0-9]{1,3})?(?![\p{L}\p{M}\p{Nd}]|\.[\p{L}\p{M}\p{Nd}])|(?<![\p{L}\p{M}\p{Nd}.-])[\p{Script=Latin}\p{Script=Cyrillic}](?:\.[\p{Script=Latin}\p{Script=Cyrillic}]){1,2}(?:\.(?=[ )]|$)|(?=…))|(?<=[\p{L}\p{M}\p{Nd})])\.(?=[ )]|$))|\."#, " ")
    /// Five digits, or seven with no more between them than a telephone number has, or a time. Two years such as 2026-2027 are kept, if they stand alone.
    static let number = Step(#"((?<![\p{L}\p{M}\p{Nd}.:\-–—]|\+[ (]{0,4})(?:19|20)[0-9]{2}[\-–—](?:19|20)[0-9]{2}(?![\p{L}\p{M}]|[ .:()\-–—+\p{M}]*\p{Nd}))|\p{Nd}(?:[ .:()\-–—+\p{M}]*\p{Nd}){6,}|\p{Nd}{5,}"#, "…")
    static let gaps = Step(#"…(?: *…)+"#, "…")
    static let ending = Step(#"[ .,;!?(\-–—\&%+…]+$"#, "")
}

/// Puts something else in the place of whatever fits a pattern.
private struct Step: Sendable {
    private let pattern: NSRegularExpression
    /// Is given what the brackets of the pattern have found, if it has any and they found something.
    private let change: @Sendable (String?) -> String

    init(_ pattern: String, change: @escaping @Sendable (String?) -> String) {
        self.pattern = try! NSRegularExpression(pattern: pattern) // ours, and run by every test
        self.change = change
    }

    /// What the brackets have found stays as it is.
    init(_ pattern: String, _ filler: String) { self.init(pattern) { $0 ?? filler } }

    func apply(to text: String) -> String {
        let whole = text as NSString
        var changed = "", place = 0
        for found in pattern.matches(in: text, range: NSRange(location: 0, length: whole.length)) {
            let kept = found.numberOfRanges > 1 ? found.range(at: 1) : NSRange(location: NSNotFound, length: 0)
            changed += whole.substring(with: NSRange(location: place, length: found.range.location - place))
            changed += change(kept.location == NSNotFound ? nil : whole.substring(with: kept))
            place = found.range.upperBound
        }
        return place == 0 ? text : changed + whole.substring(from: place)
    }
}

private extension Unicode.Scalar {
    var isDigit: Bool { properties.generalCategory == .decimalNumber }
    var isMark: Bool { [.nonspacingMark, .spacingMark, .enclosingMark].contains(properties.generalCategory) }
    var isLetter: Bool { [.uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter].contains(properties.generalCategory) }
}
