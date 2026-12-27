import Core

/// Which cards there are to show, and in what order: the broker's list, and what has been done here that it does not know yet.
struct CardQueue {
    private var cards: [RequestCard] = []
    /// Dealt with here; a list from the broker that is still on its way must not bring them back.
    private var leaving: Set<RequestID> = []
    /// The card that was answered, until it is known what became of the answer, and longer if that went wrong.
    private(set) var answered: CardFace?

    /// The front one first. It stays in front until it is over, whatever comes in behind it.
    var faces: [CardFace] {
        [answered].compactMap(\.self) + cards.filter { !leaving.contains($0.id) }.map(CardFace.init)
    }

    mutating func receive(_ latest: [RequestCard]) {
        cards = latest
        leaving.formIntersection(latest.map(\.id))
    }

    /// Keeps an answered card in front, as `kind` shows it.
    mutating func keep(_ face: CardFace, as kind: CardFace.Kind) {
        leaving.insert(face.id)
        answered = face.with(kind)
    }

    mutating func drop(_ id: RequestID) {
        leaving.insert(id)
        if answered?.id == id { answered = nil }
    }
}
