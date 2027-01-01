@testable import Announcing
import SpokenWords
import Testing

struct UtteranceTests {
    private let agents = Spoken.Crowd(one: "agent needs you", many: "agents need you")
    private func phrase(_ words: String, _ place: String? = nil) -> SpokenPhrase { SpokenPhrase(words, place) }

    private func text(_ all: [(SpokenPhrase, Spoken.Crowd?)], withNames: Bool = true) -> String? { Utterance.text(all.map { (phrase: $0.0, crowd: $0.1) }, withNames: withNames) }

    @Test func oneIsSaidAsItIs() {
        #expect(text([]) == nil)
        #expect(text([(phrase("Claude needs you", "in shop"), agents)]) == "Claude needs you, in shop.")
        #expect(text([(phrase("Claude needs you", "in shop"), agents)], withNames: false) == "Claude needs you.")
    }

    @Test func twoShortOnesAreBothSaid() {
        let all = [(phrase("Claude needs you", "in shop"), agents as Spoken.Crowd?), (phrase("Codex is done", "in api"), nil)]
        #expect(text(all) == "Claude needs you, in shop. Codex is done, in api.")
        let long = phrase(String(repeating: "a", count: Utterance.short - 27)) // with its full stop
        #expect(text([(phrase("Claude needs you", "in shop"), agents), (long, nil)])?.hasSuffix("aaa.") == true)
        #expect(text([(phrase("Claude needs you", "in shop!"), agents), (long, nil)]) == "Claude needs you, in shop!. And one more thing.")
    }

    @Test func twoThatSoundTheSameAreCounted() {
        #expect(text([(phrase("Claude needs you", "in shop"), agents), (phrase("Claude needs you", "in api"), agents)], withNames: false) == "Claude needs you. And one more agent needs you.")
    }

    @Test(arguments: [(3, "And two more agents need you."), (4, "And three more agents need you."), (11, "And ten more agents need you."), (12, "And 11 more agents need you.")])
    func ofMoreTheOthersAreCounted(count: Int, rest: String) {
        #expect(text(Array(repeating: (phrase("Claude needs you"), agents), count: count)) == "Claude needs you. \(rest)")
    }

    @Test func differentOnesAreThings() {
        let all = [(phrase("Claude needs you"), agents as Spoken.Crowd?), (phrase("Codex needs you"), agents), (phrase("A build has failed"), nil), (phrase("X"), nil)]
        #expect(text(all) == "Claude needs you. And three more things.")
        #expect(text([all[2], all[0], all[3]]) == "A build has failed. And two more things.", "whoever is counted first")
    }
}
