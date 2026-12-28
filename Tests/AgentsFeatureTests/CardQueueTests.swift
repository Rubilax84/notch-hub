@testable import AgentsFeature
@testable import Core
import Testing
import TestSupport

struct CardQueueTests {
    private let a = CardQueueTests.card(), b = CardQueueTests.card(), c = CardQueueTests.card()

    private static func card() -> RequestCard {
        RequestCard(id: RequestID(), request: PermissionRequest(source: .test, sessionID: "s", folder: nil, tool: nil, parts: []), kind: .answerable(deadline: .now))
    }

    private func queue(_ cards: [RequestCard]) -> CardQueue {
        var queue = CardQueue()
        queue.receive(cards)
        return queue
    }

    @Test func showsTheBrokersListInItsOrder() {
        #expect(queue([]).faces.isEmpty)
        #expect(queue([a, b, c]).faces == [a, b, c].map(CardFace.init))
    }

    @Test func anAnsweredCardStaysInFrontAndIsThereOnce() {
        var queue = queue([a, b])
        let face = CardFace(a), sending = CardFace.Kind.sending(deadline: .now)
        queue.keep(face, as: sending)
        #expect(queue.faces == [face.with(sending), CardFace(b)])
        queue.receive([a, b, c]) // sent before the broker heard of it
        #expect(queue.faces.map(\.id) == [a.id, b.id, c.id])
        queue.receive([b, c])
        queue.keep(face, as: .unconfirmed(isCertain: false))
        #expect(queue.faces.map(\.id) == [b.id, c.id, a.id] && queue.faces[2].kind == .unconfirmed(isCertain: false))
    }

    /// In front it would hide a request until that one's time is up.
    @Test func whatOnlyTellsSomethingStandsBehindWhatCanBeAnswered() {
        var notice = a
        notice.kind = .notice(.checkInAgent)
        var queue = queue([notice, b])
        #expect(queue.faces.map(\.id) == [b.id, a.id])
        queue.keep(CardFace(b), as: .unconfirmed(isCertain: true))
        queue.receive([notice, c])
        #expect(queue.faces.map(\.id) == [c.id, a.id, b.id])
        queue.keep(CardFace(c), as: .unconfirmed(isCertain: true)) // the first doubt is not lost to the second
        #expect(queue.faces.map(\.id) == [a.id, b.id, c.id])
    }

    @Test func aDroppedCardDoesNotComeBackWithAnOldList() {
        var queue = queue([a, b])
        queue.drop(a.id)
        queue.receive([a, b, c])
        #expect(queue.faces.map(\.id) == [b.id, c.id])
        queue.receive([b, c])
        #expect(queue.faces.map(\.id) == [b.id, c.id])
    }

    @Test func droppingOneLeavesTheAnsweredOneAlone() {
        var queue = queue([a, b])
        queue.keep(CardFace(a), as: .unconfirmed(isCertain: true))
        queue.drop(b.id)
        #expect(queue.faces.map(\.id) == [a.id])
        queue.drop(a.id)
        #expect(queue.faces.isEmpty)
    }
}
