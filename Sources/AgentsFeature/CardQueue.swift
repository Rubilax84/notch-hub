import Core

/// Which cards there are to show, and in what order: the broker's list, and what has been done here that it does not know yet.
struct CardQueue {
    private var cards: [RequestCard] = []
    /// Dealt with here; a list from the broker that is still on its way must not bring them back.
    private var leaving: Set<RequestID> = []
    /// The card that was answered, until it is known what became of the answer.
    private var sending: CardFace?
    /// Those whose answer may not have arrived. They only say so.
    private var doubts: [CardFace] = []

    /// The front one first. A request stays in front until it is over, whatever comes in behind it. What only tells something stands behind
    /// all that can still be answered: in front it would hide a request until its time is up.
    var faces: [CardFace] {
        let here = cards.filter { !leaving.contains($0.id) }.map(CardFace.init)
        return [sending].compactMap(\.self) + here.filter(\.isAnswerable) + here.filter { !$0.isAnswerable } + doubts
    }

    mutating func receive(_ latest: [RequestCard]) {
        cards = latest
        leaving.formIntersection(latest.map(\.id))
    }

    /// Keeps an answered card, as `kind` shows it.
    mutating func keep(_ face: CardFace, as kind: CardFace.Kind) {
        drop(face.id)
        if case .unconfirmed = kind { doubts.append(face.with(kind)) } else { sending = face.with(kind) }
    }

    mutating func drop(_ id: RequestID) {
        leaving.insert(id)
        if sending?.id == id { sending = nil }
        doubts.removeAll { $0.id == id }
    }
}
