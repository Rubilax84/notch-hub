import SpokenWords

/// Of whom something was said lately, so that one thing is not said twice: once as a card, which knows what is asked, and once as no more than
/// that somebody waits. Two cards are always two things. A card that is over counts too, said or not: whoever has answered it waits for nobody.
struct SaidSubjects {
    typealias Instant = ContinuousClock.Instant
    /// The lists of sessions may tell of a wait only after its card is gone.
    static let just = Duration.seconds(5)

    private struct Key: Hashable {
        let subject: String
        let topic: Spoken.Topic

        init?(_ telling: Telling) {
            guard let subject = telling.spoken.subject else { return nil }
            (self.subject, topic) = (subject, telling.spoken.topic)
        }
    }

    /// The last moment at which a card was there or began to be said.
    private var cards: [Key: Instant] = [:]
    /// What was said of it without a card, by its id, for as long as that is so and no card has come for it.
    private var bare: [Key: String] = [:]

    mutating func began(_ tellings: [Telling], at now: Instant) {
        note(cards: tellings.filter(\.isCard), at: now)
        for telling in tellings where !telling.isCard { Key(telling).map { bare[$0] = telling.id } }
    }

    /// These cards are gone.
    mutating func ended(_ cards: [Telling], at now: Instant) { note(cards: cards, at: now) }

    private mutating func note(cards latest: [Telling], at now: Instant) {
        guard !latest.isEmpty else { return }
        cards = cards.filter { now - $0.value < Self.just }
        for card in latest { Key(card).map { cards[$0] = now } }
    }

    /// `new` are those that have come to be so once more.
    mutating func follow(new: Set<String>, all: Set<String>) { bare = bare.filter { all.contains($0.value) && !new.contains($0.value) } }

    /// Whether the card only tells more of what was said already. One card for each time that it was.
    mutating func covers(card: Telling) -> Bool { Key(card).map { bare.removeValue(forKey: $0) != nil } ?? false }

    /// Whether a card says it better: one that stands, or was said just now.
    func covers(_ telling: Telling, cards standing: [Telling], at now: Instant) -> Bool {
        guard !telling.isCard, let key = Key(telling) else { return false }
        return standing.contains { Key($0) == key } || cards[key].map { now - $0 < Self.just } ?? false
    }
}
