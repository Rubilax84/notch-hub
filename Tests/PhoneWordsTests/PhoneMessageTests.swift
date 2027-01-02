@testable import PhoneWords
import Testing

struct PhoneMessageTests {
    private static let agent = PhoneFact(.claude, .waits(nil), in: "/work/shop", titled: "Checkout tests"), stopped = PhoneFact(.codex, .failed(.limit))

    @Test(arguments: [
        ([], .agents), ([agent, stopped], .agents), ([.build(in: nil)], .builds), ([.review(in: nil), .review(in: "a/b")], .reviews),
        ([.build(in: nil), .review(in: nil)], .others), ([agent, .build(in: nil)], .others), ([.start(of: .claude, in: nil)], .others),
    ] as [([PhoneFact], PhoneMessage.Rest)])
    func itSaysWhatTheOthersAre(others: [PhoneFact], rest: PhoneMessage.Rest) {
        let message = PhoneMessage(.build(in: nil), and: others)
        #expect(message.fact == .build(in: nil) && message.more == others.count && message.rest == rest, "whatever the first one is")
    }

    @Test func noMoreAreCountedThanTheRelayTakes() { #expect(PhoneMessage(Self.agent, and: Array(repeating: Self.stopped, count: 15)).more == 9) }

    @Test func onlyTheNamesChange() {
        let message = PhoneMessage(Self.agent, and: [.build(in: nil), .build(in: nil)]).telling(session: false, project: true, question: false)
        #expect(message == PhoneMessage(PhoneFact(.claude, .waits(nil), in: "/work/shop"), and: [.build(in: nil), .build(in: nil)]))
    }
}
