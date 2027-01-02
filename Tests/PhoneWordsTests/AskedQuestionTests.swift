import Foundation
@testable import PhoneWords
import Testing

struct AskedQuestionTests {
    private struct Shared: Decodable { let question: String, words: String? }

    /// The relay sends it through its own rule again, so both have to be one: relay/test/plainWords.test.ts.
    @Test func everySharedQuestionIsWhatTheFileSays() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../relay/test/questions.json").standardizedFileURL
        let questions = try JSONDecoder().decode([Shared].self, from: Data(contentsOf: file))
        #expect(questions.count >= 12)
        for shared in questions {
            #expect(PlainWords.question.of(shared.question) == shared.words, "\(shared.question.debugDescription)")
            if let words = shared.words { #expect(AskedQuestion(shown: words)?.words == words && words.unicodeScalars.count <= 200) }
        }
    }

    @Test func onlyWhatWaitsWithAQuestionAsksOne() {
        func asked(_ matter: PhoneFact.Matter) -> String? { PhoneFact(.claude, matter, asking: "Which \u{27E8}U+2013\u{27E9} one?").asked?.words }
        #expect(asked(.waits(.question)) == "Which \u{2013} one?")
        for matter in [PhoneFact.Matter.waits(nil), .waits(.plan), .waits(.command), .failed(nil), .test] { #expect(asked(matter) == nil) }
        #expect(PhoneFact(.claude, .waits(.question)).asked == nil && PhoneFact(.claude, .waits(.question), asking: "12345").asked == nil)
    }

    @Test func aFactDescribesItselfWithoutWhatOthersHaveWritten() {
        let fact = PhoneFact(.claude, .waits(.question), in: "/work/secret", titled: "Secret", asking: "Secret?")
        var dumped = ""
        dump(PhoneMessage(fact), to: &dumped)
        for text in ["\(fact)", fact.debugDescription, "\([fact])", "\(PhoneMessage(fact))", dumped] { #expect(text.contains("question") && !text.lowercased().contains("secret")) }
    }

    @Test(arguments: [true, false]) func itStaysOnlyWhereItIsWanted(isWanted: Bool) {
        let fact = PhoneFact(.claude, .waits(.question), in: "/work/shop", titled: "Checkout tests", asking: "Which?"), other = PhoneFact(.claude, .waits(nil), titled: "New")
        #expect(fact.telling(session: true, project: true, question: isWanted).asked?.words == (isWanted ? "Which?" : nil))
        #expect(PhoneMessage(fact).telling(session: false, project: false, question: isWanted).fact == PhoneFact(.claude, .waits(.question), asking: isWanted ? "Which?" : nil))
        #expect(fact.titled(asIn: [other]).asked?.words == "Which?", "another name is the same question")
    }
}
