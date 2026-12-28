/// What is shown is what will run: two different texts never look the same by this. The rule is one for all sources and all screens.
extension String {
    /// The same text with every character that would not be seen, would change how others are seen, or passes for a plain one, spelled out.
    /// Line breaks and tabs stay.
    public var visible: String { spelled(keepsLines: true) }

    /// The same for a name, which stands on one line: a break would hide the rest of it.
    public var visibleInLine: String { spelled(keepsLines: false) }

    private func spelled(keepsLines: Bool) -> String {
        // Most text is done with here.
        guard !utf8.allSatisfy({ (0x20..<0x7F).contains($0) || keepsLines && ($0 == 0x0A || $0 == 0x09) }) else { return self }
        var marks = MarkCount()
        return unicodeScalars.reduce(into: "") { text, scalar in
            let isBreak = scalar == "\n" || scalar == "\t"
            let isSpelled = isBreak ? !keepsLines : scalar.isHidden || scalar.looksPlain || marks.isTooMuch(scalar)
            marks.follow(scalar, isSpelled: isSpelled)
            text += isSpelled ? scalar.spelled : String(scalar)
        }
    }
}

extension Unicode.Scalar {
    /// By its number: `⟨U+202E⟩`.
    public var spelled: String {
        let number = String(value, radix: 16, uppercase: true)
        return "\u{27E8}U+" + String(repeating: "0", count: max(0, 4 - number.count)) + number + "\u{27E9}"
    }

    fileprivate var isHidden: Bool {
        switch properties.generalCategory {
        case .control, .format, .lineSeparator, .paragraphSeparator, .privateUse, .surrogate, .unassigned: true
        // Another space than the usual one is another character to a shell.
        case .spaceSeparator: self != " "
        // An empty Braille cell and the place of an object are symbols to Unicode and gaps to the eye.
        // The bracket begins a character that is spelled out: standing for itself it would pass for one.
        default: properties.isDefaultIgnorableCodePoint || self == "\u{2800}" || self == "\u{FFFC}" || self == "\u{27E8}"
        }
    }

    fileprivate var isMark: Bool {
        switch properties.generalCategory {
        case .nonspacingMark, .spacingMark, .enclosingMark: true
        default: false
        }
    }

    fileprivate var isLetter: Bool {
        switch properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter: true
        default: false
        }
    }
}

/// Marks belong on a letter, one or two of them. More pile up over the lines beside theirs,
/// one on a space looks like a sign of its own, and one that encloses is drawn over its neighbours.
private struct MarkCount {
    private static let most = 2
    /// How many more there is room for on what came last.
    private var room = 0

    func isTooMuch(_ scalar: Unicode.Scalar) -> Bool {
        scalar.isMark && (room == 0 || scalar.properties.generalCategory == .enclosingMark)
    }

    mutating func follow(_ scalar: Unicode.Scalar, isSpelled: Bool) {
        if isSpelled { room = 0 } else if scalar.isMark { room -= 1 } else { room = scalar.isLetter ? Self.most : 0 }
    }
}
