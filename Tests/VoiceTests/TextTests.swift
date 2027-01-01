import Foundation
import Testing
@testable import notch_voice

struct TextTests {
    @Test(arguments: [
        ("Claude needs you.", true), ("", false), ("  \u{A0} ", false), ("a\nb", false), ("a\u{7}", false), ("a\u{2028}b", false), ("a\u{2029}b", false),
        (String(repeating: "a", count: 300), true), (String(repeating: "a", count: 301), false), ("e" + String(repeating: "\u{301}", count: 300), false),
    ])
    func onlyAShortSentenceIsSpoken(text: String, isFit: Bool) { #expect(SpokenText.isFit(text) == isFit) }

    @Test func textIsCutAtItsMarks() {
        #expect(Punctuation.parts(of: "One , two: 1,250 or 3.5. End") == [.words("One"), .marks(" , "), .words("two"), .marks(": "), .words("1,250 or 3.5"), .marks(". "), .words("End")])
        #expect(Punctuation.parts(of: ".5 5. 5,a") == [.marks("."), .words("5 5"), .marks(". "), .words("5"), .marks(","), .words("a")])
        #expect(Punctuation.parts(of: " a  b ") == [.words(" a  b ")])
        #expect(Punctuation.parts(of: "") == [])
    }

    /// Each word comes back with the number of words it was pronounced among.
    private func counted(_ words: String) -> String {
        let all = words.split(separator: " ")
        return all.map { "\($0)\(all.count)" }.joined(separator: " ")
    }

    @Test func wordsAroundQuotesArePronouncedTogetherAndOthersAlone() {
        #expect(Punctuation.pronounced("Session \"fix it\" is done, now", by: counted) == "Session5 \"fix5 it5\" is5 done5, now1")
        #expect(Punctuation.pronounced("a (b) c: \"d\"", by: counted) == "a3 (b3) c3: \"d1\"")
    }

    @Test func whereWordsWereJoinedTheMarksStayWithThoseSaidAlone() {
        let joins = { (words: String) in words == "a b" ? "ab" : counted(words) }
        #expect(Punctuation.pronounced("a \"b", by: joins) == "a1 \"b1")
        #expect(Punctuation.pronounced("a \"b", by: { $0 == "b" ? "" : counted($0) }) == "a1 \"", "nothing was said for one of them")
    }

    @Test func signsTheModelDoesNotKnowAreLeftOut() {
        #expect(Tokens.of("ab") == [43, 44])
        #expect(Tokens.of(" a [ ] b_ ") == [43, 16, 44])
        #expect(Tokens.of("[]").isEmpty)
        #expect(Tokens.numbers.count == 114 && Set(Tokens.numbers.values).count == 114)
    }

    @Test(.enabled(if: VoiceBox.hasParts, "needs the libraries: scripts/voice-parts.sh"))
    func soundsAsKokoroWasTrained() throws {
        let parts = VoiceBox.parts
        let pronunciation = try Pronunciation(Library(parts.appending(path: "lib/libespeak-ng.dylib")), data: parts.appending(path: "data"))
        for (text, sounds) in pronounced { #expect(Tokens.of(pronunciation.sounds(of: text)) == Tokens.of(sounds), "\(text)") }
        #expect(throws: Library.Missing.self) { _ = try Pronunciation(Library(parts.appending(path: "lib/none.dylib")), data: parts) }
        #expect(throws: Library.Missing.self, "without its data") {
            _ = try Pronunciation(Library(parts.appending(path: "lib/libespeak-ng.dylib")), data: parts.appending(path: "none"))
        }
    }
}
