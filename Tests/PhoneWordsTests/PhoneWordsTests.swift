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

    @Test func ofABuildAReviewAndAStartTheProjectAloneIsTold() {
        let facts: [PhoneFact] = [.build(in: "acme/tools/shop-api"), .review(in: "acme/shop-api"), .start(of: nil, in: "~/work/shop-api")]
        for fact in facts { #expect(fact.project?.words == "shop api" && fact.session == nil && fact.telling(session: true, project: false, question: false).project == nil) }
        #expect(facts.map { $0.telling(session: false, project: true, question: false) } == facts && PhoneFact.build(in: "acme/one-two-three-four").project == nil && PhoneFact.start(of: .claude, in: "~").project == nil)
    }

    @Test func ofATitleTheNameThatMayBeSentAloneIsTold() {
        #expect(PhoneFact(.claude, .waits(nil), titled: "Checkout @tests").session?.words == "Checkout tests")
        #expect(PhoneFact(.claude, .waits(nil), titled: "Shop \u{27E8}U+2013\u{27E9} api").session?.words == "Shop \u{2013} api", "as the list shows it")
        #expect(PhoneFact(.claude, .waits(nil), titled: "12345").session == nil && PhoneFact(.claude, .waits(nil), in: "/work/shop").session == nil)
    }

    @Test(arguments: [(true, true), (true, false), (false, true), (false, false)])
    func onlyTheNamesThatAreWantedStay(session: Bool, project: Bool) {
        let fact = PhoneFact(.codex, .failed(.limit), in: "/work/shop", titled: "Checkout tests").telling(session: session, project: project, question: false)
        #expect(fact == PhoneFact(.codex, .failed(.limit), in: project ? "/work/shop" : nil, titled: session ? "Checkout tests" : nil))
        #expect((fact.session != nil) == session && (fact.project != nil) == project)
    }

    @Test func theFirstNameThatIsKnownIsTaken() {
        let fact = PhoneFact(.claude, .waits(.edit), in: "/work/shop", titled: "Old"), bare = PhoneFact(.codex, .waits(nil), in: "/work/other")
        #expect(fact.titled(asIn: [bare, PhoneFact(.codex, .waits(nil), titled: "New"), fact]) == PhoneFact(.claude, .waits(.edit), in: "/work/shop", titled: "New"), "and nothing else")
        #expect(fact.titled(asIn: [bare]) == fact && fact.titled(asIn: []) == fact)
    }
}
