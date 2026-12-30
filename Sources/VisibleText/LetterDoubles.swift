/// Letters of other alphabets that pass for plain ones: `gіthub.com` with a Cyrillic "і" is another place.
///
/// Spelled out one by one, no text in those languages could be read. So it is the word that decides: a letter stays where its word cannot be
/// taken for a plain one, and is spelled out beside Latin letters, or where the whole word is made of such letters.
struct LetterDoubles {
    private let scalars: [Unicode.Scalar]
    /// In a name the word after it tells as well as the one before it. In a command the first word is what runs.
    private let isName: Bool

    /// The places in `scalars` of all that are to be spelled out.
    static func places(in scalars: [Unicode.Scalar], isName: Bool) -> Set<Int> {
        guard scalars.contains(where: \.isDouble) else { return [] }
        return LetterDoubles(scalars: scalars, isName: isName).places()
    }

    private func places() -> Set<Int> {
        var found: Set<Int> = [], start = 0
        while start < scalars.count {
            guard scalars[start].isOfWord else { start += 1; continue }
            let end = scalars[start...].firstIndex { !$0.isOfWord } ?? scalars.count
            let word = start..<end
            if passesForPlain(word) { found.formUnion(word.filter { scalars[$0].isDouble }) }
            start = end
        }
        return found
    }

    private func passesForPlain(_ word: Range<Int>) -> Bool {
        let letters = scalars[word]
        guard letters.contains(where: \.isDouble) else { return false }
        if letters.contains(where: \.isLatin) { return true }
        return !letters.contains(where: \.isUnlikeLatin) && !isInAForeignSentence(word)
    }

    /// "видалити усі файли": between words nobody takes for Latin ones, neither is this one.
    private func isInAForeignSentence(_ word: Range<Int>) -> Bool {
        let before = scalars[..<word.lowerBound], after = scalars[word.upperBound...]
        if before.last == " ", isForeign(before.dropLast().reversed() as ReversedCollection) { return true }
        return isName && before.isEmpty && after.first == " " && isForeign(after.dropFirst())
    }

    /// Whether what comes first, up to the next space, is a word of another alphabet and nothing else. A comma may stand at its end.
    private func isForeign(_ text: some Collection<Unicode.Scalar>) -> Bool {
        let piece = text.prefix { $0 != " " && $0 != "\n" && $0 != "\t" }
        return piece.contains(where: \.isUnlikeLatin) && piece.allSatisfy { ($0.isOfWord || $0 == ",") && !$0.isLatin }
    }
}

extension Unicode.Scalar {
    /// The plain letter it passes for, but for the wide ones.
    var plainLetter: Unicode.Scalar? { Self.doubles[self] }
}

private extension Unicode.Scalar {
    var isOfWord: Bool {
        switch properties.generalCategory {
        case .decimalNumber: true
        case let category: category.isLetter || category.isMark
        }
    }

    var isDouble: Bool { value > 0x7F && (Self.doubles[self] != nil || Self.wide.contains(self)) }

    /// Of the alphabet that commands are written in, with all its accents.
    var isLatin: Bool { (value < 0x250 || (0x1E00...0x1EFF).contains(value)) && properties.generalCategory.isLetter && !isDouble }

    var isUnlikeLatin: Bool { properties.generalCategory.isLetter && !isLatin && !isDouble }

    /// From Unicode's own list (UTS 39), drawn at 12 pt beside the plain letter in the font of commands and in that of names: those of which
    /// in either at most 0.20 of the ink lies elsewhere. The Turkish "ı" and the Icelandic "þ" are left out: they are of Latin alphabets,
    /// and a dot or a stroke tells them apart.
    private static let doubles = plainSigns([
        ("3", "\u{0417}"),
        ("8", "\u{1031A}"),
        ("A", "\u{0391}\u{0410}\u{13AA}\u{A4EE}\u{102A0}\u{16F40}"),
        ("a", "\u{0430}"),
        ("B", "\u{0392}\u{0412}\u{13F4}\u{2C82}\u{A4D0}\u{10282}\u{102A1}"),
        ("C", "\u{0421}"),
        ("c", "\u{03F2}\u{0441}\u{1D04}"),
        ("D", "\u{A4D3}"),
        ("E", "\u{0395}\u{0415}\u{2D39}\u{A4F0}\u{10286}\u{118A6}\u{118AE}"),
        ("e", "\u{0435}\u{04BD}"),
        ("F", "\u{03DC}\u{A4DD}\u{10287}"),
        ("f", "\u{017F}\u{0192}"),
        ("g", "\u{0261}\u{0581}"),
        ("H", "\u{0397}\u{041D}\u{13BB}\u{2C8E}\u{A4E7}\u{102CF}"),
        ("h", "\u{04BB}"),
        ("I", "\u{0196}\u{0399}\u{0406}\u{04C0}\u{0627}\u{07CA}\u{FE8D}\u{10309}"),
        ("i", "\u{0456}"),
        ("J", "\u{0408}\u{13AB}"),
        ("j", "\u{03F3}\u{0458}"),
        ("K", "\u{039A}\u{041A}\u{13E6}\u{212A}\u{2C94}\u{A4D7}"),
        ("L", "\u{13DE}\u{2CD0}\u{A4E1}\u{1041B}\u{10526}\u{118A3}\u{16F16}"),
        ("l", "\u{04CF}\u{2C92}\u{2D4F}\u{A4F2}\u{1028A}\u{16F28}"),
        ("M", "\u{039C}\u{03FA}\u{041C}\u{A4DF}"),
        ("N", "\u{039D}\u{2C9A}\u{A4E0}"),
        ("n", "\u{0578}"),
        ("O", "\u{039F}\u{041E}\u{0555}\u{2C9E}\u{2D54}\u{A4F3}\u{10292}\u{102AB}\u{104C2}"),
        ("o", "\u{03BF}\u{043E}\u{0585}\u{0D20}\u{10FF}\u{1D0F}\u{2C9F}\u{1042C}\u{104EA}"),
        ("P", "\u{03A1}\u{0420}\u{13E2}\u{2CA2}\u{A4D1}\u{10295}"),
        ("p", "\u{03C1}\u{0440}"),
        ("q", "\u{051B}"),
        ("R", "\u{13A1}\u{A4E3}\u{16F35}"),
        ("r", "\u{1D26}"),
        ("S", "\u{0405}\u{054F}\u{13DA}"),
        ("s", "\u{0455}\u{A731}"),
        ("T", "\u{03A4}\u{0422}\u{13A2}\u{2CA6}\u{A4D4}\u{10297}\u{102B1}\u{118BC}\u{16F0A}"),
        ("U", "\u{054D}\u{A4F4}\u{104CE}\u{16F42}"),
        ("u", "\u{03C5}\u{057D}\u{1D1C}\u{104F6}"),
        ("V", "\u{0474}\u{13D9}\u{2D38}\u{A4E6}\u{A6DF}\u{118A0}\u{16F08}"),
        ("v", "\u{0475}\u{1D20}\u{ABA9}"),
        ("W", "\u{051C}\u{13B3}\u{A4EA}"),
        ("w", "\u{051D}\u{AB83}"),
        ("X", "\u{03A7}\u{0425}\u{2CAC}\u{2D5D}\u{A4EB}\u{10290}\u{102B4}"),
        ("x", "\u{0445}"),
        ("Y", "\u{03A5}\u{04AE}\u{2CA8}\u{A4EC}\u{102B2}\u{16F43}"),
        ("y", "\u{0443}\u{04AF}"),
        ("Z", "\u{0396}\u{13C3}\u{A4DC}\u{118A9}"),
        ("z", "\u{1D22}\u{AB93}"),
    ])

    /// Latin letters and digits once more, as wide as a Chinese sign.
    private static let wide: ClosedRange<Unicode.Scalar> = "\u{FF10}"..."\u{FF5A}"
}
