import Foundation

/// Words in any language that are read and never run: questions, options, plans. Dashes, quotes, letters of all alphabets and emoji stand as
/// they are, for spelled out by the rule for commands (`visible`) nobody could read them. What is not seen is spelled out here as well.
public struct Prose {
    private let text: String
    private let scalars: [Unicode.Scalar]

    public init(_ text: String) {
        self.text = text
        scalars = Array(text.unicodeScalars)
    }

    /// Line breaks and tabs stay.
    public var visible: String { spelled(keepsLines: true) }
    public var visibleInLine: String { spelled(keepsLines: false) }

    /// Whether each of its characters is seen, a line break and a tab counting as hidden.
    public var hidesNothing: Bool { !scalars.indices.contains(where: isHidden) }

    /// The same for two texts that a person could take for each other. Not to be shown.
    public var look: String {
        var look = String.UnicodeScalarView()
        for scalar in text.decomposedStringWithCompatibilityMapping.unicodeScalars where !scalar.properties.isDefaultIgnorableCodePoint {
            look.append(scalar.plainLetter ?? scalar.plainSign ?? scalar)
        }
        return String(look).split(separator: " ").joined(separator: " ")
    }

    private func spelled(keepsLines: Bool) -> String {
        var marks = MarkCount(), shown = String.UnicodeScalarView()
        shown.reserveCapacity(text.utf8.count)
        for (place, scalar) in scalars.enumerated() {
            // An emoji is a sign with no room for marks, whatever it is made of.
            let category = isOfEmoji(place) ? .otherSymbol : scalar.properties.generalCategory
            let isBreak = scalar == "\n" || scalar == "\t"
            let isSpelled = isBreak ? !keepsLines : isHidden(place) || marks.isTooMuch(category)
            marks.follow(category, isSpelled: isSpelled)
            if isSpelled { shown.append(contentsOf: scalar.spelled.unicodeScalars) } else { shown.append(scalar) }
        }
        return String(shown)
    }

    private func isHidden(_ place: Int) -> Bool {
        let scalar = scalars[place]
        if (0x20..<0x7F).contains(scalar.value) || Self.spaces.contains(scalar) { return false }
        return scalar.isHidden(scalar.properties.generalCategory) && !isOfEmoji(place)
    }

    /// Those that languages are written with, each a gap as the usual one: before a French "!", after a Russian "в", between Chinese words.
    private static let spaces: Set<Unicode.Scalar> = ["\u{A0}", "\u{202F}", "\u{3000}"]

    /// Not seen by itself, but a part of the emoji that it stands in: what gives it its colours (`⚠️`), joins two to one (`👩‍💻`), or is the key around a digit (`1️⃣`).
    private func isOfEmoji(_ place: Int) -> Bool {
        switch scalars[place] {
        case "\u{FE0F}": isPicture(place - 1) || isKey(place - 1) && scalar(place + 1) == "\u{20E3}"
        case "\u{200D}": isPicture(place + 1) && (isPicture(place - 1) || scalar(place - 1) == "\u{FE0F}" && isPicture(place - 2))
        case "\u{20E3}": isKey(place - 1) || scalar(place - 1) == "\u{FE0F}" && isKey(place - 2)
        default: false
        }
    }

    private func scalar(_ place: Int) -> Unicode.Scalar? { scalars.indices.contains(place) ? scalars[place] : nil }
    /// To Unicode the digits are emoji too.
    private func isPicture(_ place: Int) -> Bool { scalar(place).map { $0.value > 0x7F && $0.properties.isEmoji } ?? false }
    private func isKey(_ place: Int) -> Bool { scalar(place).map { "0123456789#*".unicodeScalars.contains($0) } ?? false }
}
