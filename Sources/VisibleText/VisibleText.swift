/// What is shown is what will run: two different texts never look the same by this. The rule is one for all sources and all screens.
extension String {
    /// The same text with every character that would not be seen, would change how others are seen, or passes for a plain one, spelled out.
    /// Line breaks and tabs stay.
    public var visible: String { spelled(keepsLines: true) }

    /// The same for a name, which stands on one line: a break would hide the rest of it.
    public var visibleInLine: String { spelled(keepsLines: false) }

    /// Whether each of its characters is seen, a line break and a tab counting as hidden. One that passes for another is seen all the same.
    public var hidesNothing: Bool { unicodeScalars.allSatisfy { !$0.isHidden($0.properties.generalCategory) } }

    private func spelled(keepsLines: Bool) -> String {
        // Most text is done with here.
        guard !utf8.allSatisfy({ (0x20..<0x7F).contains($0) || keepsLines && ($0 == 0x0A || $0 == 0x09) }) else { return self }
        var marks = MarkCount(), text = String.UnicodeScalarView()
        text.reserveCapacity(utf8.count)
        let scalars = Array(unicodeScalars), doubles = LetterDoubles.places(in: scalars, isName: !keepsLines)
        for (place, scalar) in scalars.enumerated() {
            let isBreak = scalar == "\n" || scalar == "\t"
            // Asked for once: to look it up takes longer than all the rest.
            let category = scalar.properties.generalCategory
            let isSpelled = isBreak ? !keepsLines : scalar.isHidden(category) || scalar.looksPlain || doubles.contains(place) || marks.isTooMuch(category)
            marks.follow(category, isSpelled: isSpelled)
            if isSpelled { text.append(contentsOf: scalar.spelled.unicodeScalars) } else { text.append(scalar) }
        }
        return String(text)
    }
}

extension Unicode.Scalar {
    /// By its number: `⟨U+202E⟩`.
    public var spelled: String {
        let number = String(value, radix: 16, uppercase: true)
        return "\u{27E8}U+" + String(repeating: "0", count: max(0, 4 - number.count)) + number + "\u{27E9}"
    }

    fileprivate func isHidden(_ category: Unicode.GeneralCategory) -> Bool {
        switch category {
        case .control, .format, .lineSeparator, .paragraphSeparator, .privateUse, .surrogate, .unassigned: true
        // Another space than the usual one is another character to a shell.
        case .spaceSeparator: self != " "
        // An empty Braille cell and the place of an object are symbols to Unicode and gaps to the eye.
        // The bracket begins a character that is spelled out: standing for itself it would pass for one.
        default: properties.isDefaultIgnorableCodePoint || self == "\u{2800}" || self == "\u{FFFC}" || self == "\u{27E8}"
        }
    }
}

extension Unicode.GeneralCategory {
    var isMark: Bool {
        switch self {
        case .nonspacingMark, .spacingMark, .enclosingMark: true
        default: false
        }
    }

    var isLetter: Bool {
        switch self {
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

    func isTooMuch(_ category: Unicode.GeneralCategory) -> Bool { category.isMark && (room == 0 || category == .enclosingMark) }

    mutating func follow(_ category: Unicode.GeneralCategory, isSpelled: Bool) {
        if isSpelled { room = 0 } else if category.isMark { room -= 1 } else { room = category.isLetter ? Self.most : 0 }
    }
}
