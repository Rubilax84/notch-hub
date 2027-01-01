import SpokenWords

/// What is to be said, and when. Knows no clock: `next` tells when to ask again.
struct Agenda {
    typealias Instant = ContinuousClock.Instant

    /// What has happened waits this long: much is over at once, and who is to blame is often known only a moment later.
    static let patience = Duration.milliseconds(800)
    /// What has not begun to be said by then is old.
    static let stale = Duration.seconds(5)
    /// Between two that nobody waits with.
    static let pause = Duration.seconds(10)
    /// Whoever has just clicked in the hub sees the next card.
    static let afterClick = Duration.milliseconds(2500)
    /// A card that had to go behind another comes again.
    private static let mostCards = 64

    struct Item {
        let telling: Telling
        let came: Instant
        var due: Instant { telling.isCard ? came : came + Agenda.patience }
        var isNeeded: Bool { telling.spoken.topic == .needed }
        /// Who waits for the user comes before all else, by whatever weight the hub shows it.
        fileprivate var rank: (Int, Int) { (isNeeded ? 1 : 0, telling.weight) }
    }

    enum Step {
        case say([Item])
        case wait(until: Instant)
    }

    private var pending: [Item] = []
    private var present: [Telling] = []
    private var cards: [String] = []
    private var clicked: Instant?
    /// When the last one was over.
    private var spoke: Instant?
    private var said = SaidSubjects()

    /// `new` of `all` that is so now has just come to be so. Of cards it is known here which are new. Gives back what is to be said, if it lasts.
    mutating func hear(_ new: [Telling], of all: [Telling], at now: Instant, isWanted: (Spoken.Topic) -> Bool) -> [Telling] {
        let isThere = Set(all.map(\.id))
        said.ended(present.filter { $0.isCard && !isThere.contains($0.id) }, at: now)
        present = all
        said.follow(new: Set(new.map(\.id)), all: isThere)
        let arrived = all.filter { $0.isCard && !cards.contains($0.id) }
        cards = (cards + arrived.map(\.id)).suffix(Self.mostCards)
        let isSeen = clicked.map { now - $0 < Self.afterClick } ?? false
        let fresh = new.filter { !$0.isCard } + arrived.filter { !said.covers(card: $0) && !isSeen }
        let taken = fresh.filter { telling in isWanted(telling.spoken.topic) && !pending.contains { $0.telling.id == telling.id } }
        pending += taken.map { Item(telling: $0, came: now) }
        return taken
    }

    mutating func click(at now: Instant) { clicked = now }

    /// `nil` when there is nothing to wait for. What it gives to say is not pending any more.
    mutating func next(at now: Instant) -> Step? {
        pending = pending.filter { isStill($0, at: now) }
        let free = spoke.map { $0 + Self.pause } ?? now, due = pending.filter { $0.due <= now }
        if due.contains(where: \.isNeeded) || !due.isEmpty && now >= free {
            pending.removeAll { $0.due <= now }
            return .say(due.enumerated().sorted { ($1.element.rank.0, $1.element.rank.1, $0.offset) < ($0.element.rank.0, $0.element.rank.1, $1.offset) }.map(\.element))
        }
        // One that will be too old by then is kept, should another be said meanwhile, and nobody waits for it.
        let moments = pending.compactMap { item in
            let moment = item.isNeeded ? item.due : max(item.due, free)
            return moment < item.came + Self.stale ? moment : nil
        }
        return moments.min().map { .wait(until: $0) }
    }

    /// It is so, is not too old, and nothing else says it.
    func isStill(_ item: Item, at now: Instant) -> Bool {
        isSo(item) && now - item.came < Self.stale && !said.covers(item.telling, cards: present.filter(\.isCard), at: now)
    }

    func isSo(_ item: Item) -> Bool { present.contains { $0.id == item.telling.id } }

    var hasCard: Bool { pending.contains(where: \.telling.isCard) }

    /// It was not said after all, and is as old as it was.
    mutating func putBack(_ items: [Item]) { pending = items + pending }
    mutating func began(_ items: [Item], at now: Instant) { said.began(items.map(\.telling), at: now) }
    mutating func ended(at now: Instant) { spoke = now }
    mutating func clear() { pending = [] }
}
