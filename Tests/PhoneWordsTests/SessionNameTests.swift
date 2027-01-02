import Foundation
@testable import PhoneWords
import Testing

struct SessionNameTests {
    private struct SharedName: Decodable { let name: String, words: String? }

    private static func shared() throws -> [SharedName] {
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../relay/test/sessionNames.json").standardizedFileURL
        return try JSONDecoder().decode([SharedName].self, from: Data(contentsOf: file))
    }

    /// The relay sends it through its own rule again, so both have to be one: relay/test/plainWords.test.ts.
    @Test func everySharedNameIsWhatTheFileSays() throws {
        let names = try Self.shared()
        #expect(names.count >= 100 && names.contains { $0.words == nil } && names.contains { $0.words != nil })
        // By scalars, for to Swift two texts are equal that are written in different ones.
        for shared in names { #expect((PlainWords.name.of(shared.name)).map { Array($0.unicodeScalars) } == shared.words.map { Array($0.unicodeScalars) }, "\(shared.name.debugDescription)") }
    }

    @Test func whatHasPassedPassesAgainAsItIs() throws {
        for words in try Self.shared().compactMap(\.words) { #expect(PlainWords.name.of(words) == words && SessionName(shown: words)?.words == words) }
    }

    /// The list spells out what is not seen and what passes for another sign. On the phone nobody could read that.
    @Test(arguments: [
        ("Shop \u{27E8}U+2013\u{27E9} tests", "Shop \u{2013} tests"), ("g\u{27E8}U+0456\u{27E9}t", "g\u{0456}t"), ("shop\u{27E8}U+202E\u{27E9}x", "shop x"), ("\u{27E8}U+1D42C\u{27E9}hop", "\u{1D42C}hop"),
        ("a \u{27E8}U+27E8\u{27E9}U+0041\u{27E9}", "a U+0041"), ("x \u{27E8}U+D800\u{27E9} y", "x y"), ("x \u{27E8}U+41\u{27E9} y", "x U+41 y"), ("evil\u{27E8}U+2024\u{27E9}example", "evil example"),
    ])
    func aSignThatTheListSpellsOutIsThatSign(shown: String, words: String) { #expect(SessionName(shown: shown)?.words == words) }

    /// However much is spelled out, as much is read as of a name without that, and a word that is cut through there is none.
    @Test func ofALongNameAsMuchIsReadWhereverItComesFrom() {
        let dash = "\u{27E8}U+10FFFF\u{27E9}", key = String(repeating: "k", count: 24)
        #expect(SessionName(shown: String(repeating: dash, count: 190) + "shop tests")?.words == "shop tests")
        #expect(SessionName(shown: String(repeating: dash, count: 190) + "shop " + key)?.words == "shop")
        #expect(SessionName(shown: String(repeating: dash, count: 201) + "shop") == nil)
    }

    /// The relay reads 1,536 bytes, a question of up to 800 among them.
    @Test(arguments: ["\u{44F}", "\u{8A66}", "\u{10428}"])
    func theLongestIsShortEnoughToBeSent(sign: Unicode.Scalar) throws {
        let name = String(repeating: String(sign), count: 20) + " " + String(repeating: String(sign), count: 19), words = try #require(PlainWords.name.of(name))
        #expect(words == name && words.unicodeScalars.count == 40 && words.utf8.count <= 160)
    }
}
