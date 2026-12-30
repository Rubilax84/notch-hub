extension Unicode.Scalar {
    /// Taken for a plain sign or digit, though a shell takes it for something else: `−−dry-run` with two minus signs is no flag.
    ///
    /// From Unicode's own list of what is mistaken for what (UTS 39), drawn in the font of the card at 12 pt beside the plain sign: those of
    /// which less than 0.37 of the ink lies elsewhere. Curly quotes stand just above that, are told apart, and are common in
    /// plain writing, as is the long dash, which that list does not take for a short one. Nor are the lines of tables and trees here, "│": they stand in many a text, and
    /// taken for a pipe one makes nothing look harmless. Letters of other alphabets are in `LetterDoubles`.
    var looksPlain: Bool { Self.lookAlikes[self] != nil || Self.mathematical.contains(self) }

    /// The plain sign it is taken for, but for those of formulas.
    var plainSign: Unicode.Scalar? { Self.lookAlikes[self] }

    private static let lookAlikes = plainSigns([
        ("-", "\u{2010}\u{2011}\u{2012}\u{2013}\u{2212}\u{FE58}"),
        (",", "\u{201A}"),
        (";", "\u{037E}"),
        (":", "\u{05C3}\u{205A}\u{2236}\u{A789}"),
        (".", "\u{2024}"),
        ("!", "\u{01C3}\u{2D51}\u{FF01}"),
        ("/", "\u{2215}\u{2CC6}"),
        ("\\", "\u{FF3C}"),
        ("'", "\u{02C8}\u{2032}\u{A78C}"),
        ("\"", "\u{2033}\u{A78B}"),
        ("`", "\u{02CB}\u{1FEF}"),
        ("~", "\u{223C}"),
        ("|", "\u{01C0}\u{2223}\u{23AE}\u{23D0}\u{2758}\u{FFE8}"),
        ("*", "\u{2736}"),
        ("L", "\u{FFA4}"),
        ("=", "\u{1400}\u{A4FF}"),
        ("^", "\u{02C4}"),
        ("+", "\u{1029B}"),
        ("8", "\u{1E8CB}"),
    ])

    /// By what passes for each.
    static func plainSigns(_ groups: [(plain: Unicode.Scalar, others: String)]) -> [Unicode.Scalar: Unicode.Scalar] {
        Dictionary(uniqueKeysWithValues: groups.flatMap { group in group.others.unicodeScalars.map { ($0, group.plain) } })
    }

    /// Latin letters and digits once more, for formulas. No language is written in them.
    private static let mathematical: ClosedRange<Unicode.Scalar> = "\u{1D400}"..."\u{1D7FF}"
}
