extension String {
    /// The same text with every character that would not be seen, or would change how others are seen, spelled out.
    /// Line breaks and tabs stay.
    var visible: String {
        guard unicodeScalars.contains(where: \.isHidden) else { return self }
        return unicodeScalars.reduce(into: "") { text, scalar in
            if scalar.isHidden {
                text += "\u{27E8}U+" + String(scalar.value, radix: 16, uppercase: true).leftPadded(to: 4) + "\u{27E9}"
            } else {
                text.unicodeScalars.append(scalar)
            }
        }
    }

    private func leftPadded(to length: Int) -> String {
        String(repeating: "0", count: max(0, length - count)) + self
    }
}

private extension Unicode.Scalar {
    var isHidden: Bool {
        switch properties.generalCategory {
        case .control: self != "\n" && self != "\t"
        case .format, .lineSeparator, .paragraphSeparator, .privateUse, .surrogate, .unassigned: true
        // Another space than the usual one is another character to a shell.
        case .spaceSeparator: self != " "
        // The last one is an empty Braille cell: a symbol to Unicode, a gap to the eye.
        default: properties.isDefaultIgnorableCodePoint || self == "\u{2800}"
        }
    }
}
