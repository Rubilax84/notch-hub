import Foundation
@testable import PhoneWords
import Testing

struct PhoneWordsTests {
    private struct SharedName: Decodable { let name: String, words: String? }

    /// The relay leaves out what does not pass its own rule, so both have to be one: relay/test/projectName.test.ts.
    @Test func everySharedNameIsWhatTheFileSays() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../relay/test/names.json").standardizedFileURL
        let names = try JSONDecoder().decode([SharedName].self, from: Data(contentsOf: file))
        #expect(names.count >= 80 && names.contains { $0.words == nil } && names.contains { $0.words != nil })
        for shared in names { #expect(PhoneName(shared.name)?.words == shared.words, "\(shared.name)") }
    }

    @Test(arguments: [("shop12-34", "shop12 34"), ("shop12-345", nil), ("v1-2345", nil)] as [(String, String?)])
    func fourDigitsPassAndFiveDoNot(name: String, words: String?) { #expect(PhoneName(name)?.words == words) }

    @Test func ofAFolderTheNameOfTheProjectAloneIsTold() {
        #expect(PhoneFact(.claude, .waits(nil), in: "/Users/anna/work/shop-api").project?.words == "shop api")
        #expect(PhoneFact(.claude, .waits(nil), in: "/Users/anna").project == nil, "a home folder is named after somebody")
        #expect(PhoneFact(.claude, .waits(nil), in: "/work/call 5551 2034").project == nil)
        #expect(PhoneFact(.claude, .waits(nil)).project == nil)
    }

    @Test func withoutItsNameAllElseIsTheSame() {
        let fact = PhoneFact(.codex, .failed(.limit), in: "/work/shop")
        #expect(fact.withoutName == PhoneFact(.codex, .failed(.limit)) && fact.withoutName.project == nil)
    }
}
