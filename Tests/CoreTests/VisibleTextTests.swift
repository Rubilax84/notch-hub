import Core
import Testing

struct VisibleTextTests {
    @Test(arguments: ["", "ls -la", "a\nb\tc", "Привіт, 世界 é e\u{301} 🙂 — «»"])
    func leavesPlainTextAlone(text: String) {
        #expect(text.visible == text)
    }

    @Test(arguments: [
        (0x00, "0000"), (0x08, "0008"), (0x0D, "000D"), (0x1B, "001B"), (0x7F, "007F"), (0x85, "0085"),   // control
        (0x202E, "202E"), (0x2067, "2067"), (0x200E, "200E"), (0x061C, "061C"),                          // direction
        (0x200B, "200B"), (0x2060, "2060"), (0xFEFF, "FEFF"), (0xAD, "00AD"), (0x3164, "3164"),           // nothing to see
        (0x115F, "115F"), (0x034F, "034F"), (0xFE0F, "FE0F"), (0xE0041, "E0041"), (0x2800, "2800"),
        (0xA0, "00A0"), (0x3000, "3000"), (0x2009, "2009"), (0x2028, "2028"), (0x2029, "2029"),           // other spaces and breaks
        (0xE000, "E000"), (0x0378, "0378"),                                                              // no agreed look
        (0xFFFC, "FFFC"), (0x27E8, "27E8"),                                                              // a gap, and what spells the others out
    ] as [(UInt32, String)])
    func spellsOutWhatIsNotSeen(value: UInt32, name: String) throws {
        let scalar = try #require(Unicode.Scalar(value))
        #expect("a\(Character(scalar))b".visible == "a⟨U+\(name)⟩b")
    }

    /// Two at most, and only on a letter: more are drawn over the lines beside them, and one on a space looks like a sign of its own.
    @Test(arguments: [
        ("e\u{302}\u{301}", "e\u{302}\u{301}"), ("e\u{302}\u{301}\u{300}x\u{301}", "e\u{302}\u{301}⟨U+0300⟩x\u{301}"),
        ("e\u{302}\u{301}\u{300}\u{301}", "e\u{302}\u{301}⟨U+0300⟩⟨U+0301⟩"),
        ("rm \u{338}tmp", "rm ⟨U+0338⟩tmp"), ("\u{301}", "⟨U+0301⟩"), ("a\n\u{301}", "a\n⟨U+0301⟩"), ("=\u{338}", "=⟨U+0338⟩"), ("a\u{20DD}", "a⟨U+20DD⟩"),
        ("a\u{200B}\u{301}", "a⟨U+200B⟩⟨U+0301⟩"), ("\u{915}\u{93F}", "\u{915}\u{93F}"),
    ])
    func marksDoNotPileUp(text: String, shown: String) {
        #expect(text.visible.unicodeScalars.elementsEqual(shown.unicodeScalars), "\(text.visible)")
    }

    /// Whoever writes the brackets himself cannot pass for a character spelled out, or the other way round.
    @Test func whatDiffersLooksDifferent() {
        let texts = ["a\u{202E}b", "a⟨U+202E⟩b", "a⟨U+27E8⟩U+202E⟩b", "ab", "a b", "a\u{A0}b", "a\u{FFFC}b"]
        #expect(Set(texts.map(\.visible)).count == texts.count)
    }

    @Test func aNameStaysOnItsLine() {
        #expect("a\nb\tc\u{202E}".visibleInLine == "a⟨U+000A⟩b⟨U+0009⟩c⟨U+202E⟩" && "a b".visibleInLine == "a b")
    }

    @Test func aReturnBeforeALineBreakShows() {
        #expect("rm -rf x\r\nls".visible == "rm -rf x⟨U+000D⟩\nls")
    }
}
