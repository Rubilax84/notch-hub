import Testing
import VisibleText

struct VisibleTextTests {
    @Test(arguments: ["", "ls -la", "a\nb\tc", "Привіт, 世界 é e\u{301} 🙂 — «»", "it’s “so” ‘far’", "├── a\n│   └── b", "٠١ ०१ ノ 、。： ’ʼ"])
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

    /// A shell takes none of them for the sign they look like.
    @Test(arguments: [
        "\u{2010}", "\u{2011}", "\u{2012}", "\u{2013}", "\u{2212}", "\u{FE58}", "\u{201A}", "\u{037E}", "\u{05C3}", "\u{205A}", "\u{2236}", "\u{A789}", "\u{2024}", "\u{01C3}",
        "\u{2D51}", "\u{FF01}", "\u{2215}", "\u{2CC6}", "\u{FF3C}", "\u{02C8}", "\u{2032}", "\u{A78C}", "\u{1400}", "\u{A4FF}", "\u{02C4}", "\u{1029B}", "\u{1E8CB}",
        "\u{2033}", "\u{A78B}", "\u{02CB}", "\u{1FEF}", "\u{223C}", "\u{01C0}", "\u{2223}", "\u{23AE}", "\u{23D0}", "\u{2758}", "\u{FFE8}", "\u{2736}", "\u{FFA4}",
        "\u{1D400}", "\u{1D68A}", "\u{1D7F6}", "\u{1D7FF}",
    ] as [Unicode.Scalar])
    func whatPassesForAPlainSignIsSpelledOut(scalar: Unicode.Scalar) {
        #expect("rm \(scalar)x".visible == "rm \(scalar.spelled)x" && "\(scalar)".visibleInLine == scalar.spelled)
    }

    /// Neither looks each word back at all of the text, nor is all of it copied for each sign: a long one held up every other request for a minute.
    @Test func aLongTextIsReadInItsLength() {
        let clock = ContinuousClock()
        let words = String(repeating: "\u{430} ", count: 300_000), hidden = String(repeating: "a\u{200B}", count: 300_000)
        for (text, read) in [(words, \String.visible), (hidden, \String.visible), (hidden, \String.prose)] {
            var shown = ""
            let took = clock.measure { shown = text[keyPath: read] }
            #expect(took < .seconds(8) && shown.hasPrefix(text == words ? "⟨U+0430⟩ ⟨U+0430⟩ " : "a⟨U+200B⟩a⟨U+200B⟩"), "\(took)")
        }
    }

    @Test func aFlagThatIsNoneShows() {
        #expect("deploy \u{2212}\u{2212}dry-run".visible == "deploy ⟨U+2212⟩⟨U+2212⟩dry-run" && "deploy --dry-run".visible == "deploy --dry-run")
        #expect("chmod \u{1D7FD}77".visible == "chmod ⟨U+1D7FD⟩77")
        #expect("\u{1D3FF}\u{1D800}".visible.contains("1D800") == false, "only the block of formulas")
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

    /// Escaped, since the point is that nobody could tell them apart here either.
    @Test(arguments: [
        ("curl g\u{456}thub.com", "curl g⟨U+0456⟩thub.com"), ("\u{441}url x", "⟨U+0441⟩url x"),          // one letter of a plain word
        ("git\u{445}аб", "git⟨U+0445⟩⟨U+0430⟩б"), ("é\u{441}", "é⟨U+0441⟩"),                             // beside Latin, though another letter tells
        ("\u{441}\u{440} a b", "⟨U+0441⟩⟨U+0440⟩ a b"), ("/tmp/\u{430}", "/tmp/⟨U+0430⟩"),              // nothing but doubles
        ("x=\u{417}0", "x=⟨U+0417⟩0"), ("\u{FF52}\u{FF4D} x", "⟨U+FF52⟩⟨U+FF4D⟩ x"), ("\u{39F}", "⟨U+039F⟩"),
        ("\u{441}\u{440} привіт b", "⟨U+0441⟩⟨U+0440⟩ привіт b"),                                       // the first word is what runs
        ("A=привіт \u{441}\u{440} b", "A=привіт ⟨U+0441⟩⟨U+0440⟩ b"), ("привіт; \u{441}\u{440}", "привіт; ⟨U+0441⟩⟨U+0440⟩"),
        ("привіт\n\u{441}\u{440}", "привіт\n⟨U+0441⟩⟨U+0440⟩"), ("кт\u{78} \u{441}", "кт\u{78} ⟨U+0441⟩"), ("12 \u{441}", "12 ⟨U+0441⟩"),
    ])
    func aLetterOfAnotherAlphabetShowsInAPlainWord(text: String, shown: String) {
        #expect(text.visible == shown)
    }

    @Test(arguments: ["Видалити усі файли", "правка и с тестом", "Так, а не", "вступ до НАТО", "το ποτάμι", "ılık þing café", "його", "файл2 і"])
    func aTextInAnotherLanguageStaysReadable(text: String) {
        #expect(text.visible == text && text.visibleInLine == text && "ls\n\(text)".visible == "ls\n\(text)")
    }

    /// Nothing runs by a name, so there the word after it tells as well. A name of one such word is still spelled out.
    @Test func aNameMayBeginWithSuchAWord() {
        #expect("А що далі".visibleInLine == "А що далі" && "А що далі".visible == "⟨U+0410⟩ що далі")
        #expect("\u{430}".visibleInLine == "⟨U+0430⟩" && "\u{430} b".visibleInLine == "⟨U+0430⟩ b" && "\u{430}/що".visibleInLine == "⟨U+0430⟩/що" && "b, \u{430} що".visibleInLine == "b, ⟨U+0430⟩ що")
    }
}

private extension String {
    var prose: String { Prose(self).visible }
}
