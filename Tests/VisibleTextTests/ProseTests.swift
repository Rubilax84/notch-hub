import Testing
import VisibleText

struct ProseTests {
    @Test(arguments: [
        "", "plain", "2–3 дня — «так», “so”, it’s… № 5 • a → b ✓", "1\u{2212}2", "в\u{A0}дом\u{202F}!\u{3000}x", "e\u{301}", "\u{410} що", "g\u{456}thub", "\u{1D400}\u{FF21}",
        "שרת אחד", "خادم", "多个，世界", "⚠️ Delete", "✅ Yes", "❤️‍🔥", "👩‍💻", "👨🏽‍⚕️", "🏳️‍🌈", "👍🏽", "🇺🇦", "1️⃣ first", "#⃣",
    ])
    func whatIsReadStandsAsItIs(text: String) {
        for shown in [Prose(text).visible, Prose(text).visibleInLine] { #expect(shown.unicodeScalars.elementsEqual(text.unicodeScalars), "\(shown)") }
        #expect(Prose(text).hidesNothing)
    }

    @Test(arguments: [
        ("a\u{202E}b", "a⟨U+202E⟩b"), ("\u{200F}", "⟨U+200F⟩"), ("a\u{2067}", "a⟨U+2067⟩"),                                   // direction
        ("a\u{200B}b", "a⟨U+200B⟩b"), ("a\u{200D}b", "a⟨U+200D⟩b"), ("a\u{200C}b", "a⟨U+200C⟩b"), ("\u{FEFF}", "⟨U+FEFF⟩"), // nothing to see
        ("a\u{AD}b", "a⟨U+00AD⟩b"), ("\u{3164}", "⟨U+3164⟩"), ("\u{2800}", "⟨U+2800⟩"), ("a\u{2009}b", "a⟨U+2009⟩b"),
        ("\u{1F3F4}\u{E0067}\u{E007F}", "\u{1F3F4}⟨U+E0067⟩⟨U+E007F⟩"), ("a\u{1B}[0m", "a⟨U+001B⟩[0m"), ("a\r", "a⟨U+000D⟩"), ("\u{27E8}", "⟨U+27E8⟩"),
        ("a\u{FE0F}", "a⟨U+FE0F⟩"), ("\u{FE0F}", "⟨U+FE0F⟩"), ("1\u{FE0F}", "1⟨U+FE0F⟩"), ("⚠\u{FE0F}\u{FE0F}", "⚠\u{FE0F}⟨U+FE0F⟩"), ("⚠\u{FE0E}", "⚠⟨U+FE0E⟩"), // an emoji it is not
        ("👩\u{200D}", "👩⟨U+200D⟩"), ("👩\u{200D}1", "👩⟨U+200D⟩1"), ("\u{200D}👩", "⟨U+200D⟩👩"), ("👩\u{200D}\u{200D}💻", "👩⟨U+200D⟩⟨U+200D⟩💻"), ("a\u{FE0F}\u{200D}👩", "a⟨U+FE0F⟩⟨U+200D⟩👩"),
    ])
    func whatIsNotSeenIsSpelledOut(text: String, shown: String) {
        #expect(Prose(text).visible.unicodeScalars.elementsEqual(shown.unicodeScalars), "\(Prose(text).visible)")
        #expect(!Prose(text).hidesNothing)
    }

    /// They are seen, but over what stands beside them.
    @Test(arguments: [
        ("e\u{302}\u{301}\u{300}", "e\u{302}\u{301}⟨U+0300⟩"), ("a \u{338}", "a ⟨U+0338⟩"), ("a\u{20DD}", "a⟨U+20DD⟩"), ("a\u{20E3}", "a⟨U+20E3⟩"), ("⚠\u{FE0F}\u{301}", "⚠\u{FE0F}⟨U+0301⟩"),
        ("a\u{FE0F}\u{20E3}", "a⟨U+FE0F⟩⟨U+20E3⟩"),
    ])
    func marksDoNotPileUp(text: String, shown: String) {
        #expect(Prose(text).visible.unicodeScalars.elementsEqual(shown.unicodeScalars), "\(Prose(text).visible)")
    }

    @Test func linesStayInATextAndNotInAName() {
        #expect(Prose("a\n\tb").visible == "a\n\tb" && Prose("a\n\tb").visibleInLine == "a⟨U+000A⟩⟨U+0009⟩b")
        #expect(!Prose("a\nb").hidesNothing && !Prose("a\tb").hidesNothing)
    }

    @Test(arguments: [
        ("a", "\u{430}"), ("Yes", "Y\u{435}s"), ("ë", "\u{451}"), ("é", "e\u{301}"), ("1-2", "1\u{2013}2"), ("a b", "a\u{A0}b"), ("a b", "a  b"), ("⚠", "⚠\u{FE0F}"), ("A", "\u{1D400}"), ("A", "\u{FF21}"),
        ("ﬁn", "fin"), ("wait...", "wait…"), ("👩💻", "👩\u{200D}💻"),
    ])
    func whatLooksTheSameHasOneLook(one: String, other: String) { #expect(Prose(one).look == Prose(other).look) }

    @Test(arguments: [("Red", "red"), ("да", "нет"), ("a", "b"), ("1", "l"), ("✅ Yes", "❌ Yes"), ("ab", "a b"), ("й", "и"), ("👍🏽", "👍🏿")])
    func whatIsToldApartHasTwo(one: String, other: String) { #expect(Prose(one).look != Prose(other).look) }
}
