import Testing
import VisibleText

struct BareWordsTests {
    @Test(arguments: [
        ("⚠️ Delete it", "Delete it", "⚠️"), ("✅Keep it", "Keep it", "✅"), ("Ask the team 🇺🇦", "Ask the team", nil), ("🚀 Ship it 🎉", "Ship it", "🚀"),
        ("🔥🔥 🚀\u{A0}Now", "Now", "🔥"), ("👩‍💻 Ask", "Ask", "👩‍💻"), ("❤️‍🔥 Yes", "Yes", "❤️‍🔥"), ("👍🏽 Yes", "Yes", "👍🏽"), ("1️⃣ first", "first", "1️⃣"), ("#⃣ tag", "tag", "#⃣"),
        ("©️ mine", "mine", "©️"), ("⛔ No", "No", "⛔"), (" ✅ Yes", "Yes", "✅"), ("✅\nYes", "Yes", "✅"), ("👩‍💻", "", "👩‍💻"), ("✅ ⚠️ ", "", "✅"),
    ] as [(String, String, Character?)])
    func emojiAroundTheWordsAreLeftOut(whole: String, words: String, opening: Character?) {
        let bare = BareWords(whole)
        #expect(bare.text == words && bare.opening == opening, "\(bare)")
    }

    @Test(arguments: [
        "", " ", "Plain", " kept ", "Say ❤️ twice", "Press 👍 or 👎 now", "1 day", "#12", "© 2026", "→ next", "✓ done", "a ™", "⚠ text", "⚠\u{FE0E} text", "5", "*",
        // What is hidden in one is spelled out by `Prose` and never goes without a word.
        "👩\u{200D} x", "✅\u{301} x", "\u{1F3F4}\u{E0067}\u{E007F} x", "1\u{FE0F} x", "✅\u{FE0F}\u{FE0F} x", "\u{200B}✅ x",
    ])
    func allElseStands(text: String) {
        let bare = BareWords(text)
        #expect(bare.text.unicodeScalars.elementsEqual(text.unicodeScalars) && bare.opening == nil, "\(bare)")
    }
}
