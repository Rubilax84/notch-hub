import PhoneWords
import Presence

/// What is to be told on the phone, and when. Knows no clock: `next` tells when to ask again.
///
/// Whoever waits is told of once, when the user is away or goes away. What has gone wrong is told of only if they were away when it did.
struct Watch: Equatable {
    /// It stands still while the Mac sleeps, so that whoever wakes it has the time to unlock it.
    typealias Instant = SuspendingClock.Instant

    /// What is over by then is not told, nor is what the user has come back for.
    static let patience = Duration.seconds(30)
    /// Without input for so long, they are away.
    static let stillness = Duration.seconds(300)
    /// Between two. The relay refuses what comes sooner.
    static let pause = Duration.seconds(10)
    /// How many the relay counts beside the first.
    static let mostMore = 9

    private struct Item: Equatable {
        let about: String
        let hasFailed: Bool
        var fact: PhoneFact
        /// The list tells of it, and not only a card.
        var isListed: Bool
        /// When to look whether the user is away.
        var look: Instant
        /// It was told, or never will be. Kept for as long as it is so, or it would be taken for a new one.
        var isDone = false

        func isOf(_ notice: Notice) -> Bool { about == notice.about && hasFailed == notice.hasFailed }
    }

    enum Step: Equatable {
        case send(PhoneFact, more: Int)
        case wait(until: Instant)
    }

    private var items: [Item] = []
    private var free: Instant?
    private var hasHeard = false

    static func isAway(_ absence: Absence) -> Bool { absence.isLocked || absence.idle >= stillness }

    /// `new` of `all` that is so now has just come to be so. Of cards it is known here which are new.
    mutating func hear(new: [Notice], all: [Notice], at now: Instant, isAway: () -> Bool) {
        // Who waits already when one begins to listen is waited for from now on.
        let new = hasHeard ? new : all
        hasHeard = true
        items.removeAll { item in !all.contains(where: item.isOf) }
        // Told anew by the list, it was over in between. A card has come a moment before the list, and is no reason.
        for notice in new where !notice.isCard { items.removeAll { $0.isOf(notice) && $0.isListed } }
        for notice in all where (notice.isCard || new.contains(notice)) && !items.contains(where: { $0.isOf(notice) }) {
            items.append(Item(about: notice.about, hasFailed: notice.hasFailed, fact: notice.fact, isListed: false, look: now + Self.patience, isDone: notice.hasFailed && !isAway()))
        }
        for place in items.indices {
            let told = all.filter(items[place].isOf)
            items[place].isListed = told.contains { !$0.isCard }
            // The card that said what it waits with may be gone before it is told, while the agent still waits with the same.
            if let fact = told.first(where: { $0.fact.matter != .waits(nil) })?.fact { items[place].fact = fact }
        }
    }

    /// The screen was locked: who locks it is going, or is back at once.
    mutating func lock(at now: Instant) {
        for place in items.indices where !items[place].hasFailed { items[place].look = now + Self.patience }
    }

    /// `nil` when there is nothing to wait for. What it gives to send is not given again. Whether the user is away is asked only when something is due.
    mutating func next(at now: Instant, _ absence: () -> Absence, isWanted: (PhoneFact) -> Bool) -> Step? {
        func open() -> [Int] { items.indices.filter { !items[$0].isDone && isWanted(items[$0].fact) } }
        let due = open().filter { items[$0].look <= now }
        if !due.isEmpty {
            if let free, now < free { return .wait(until: free) }
            let absence = absence()
            if Self.isAway(absence) {
                for place in due { items[place].isDone = true }
                let first = due.first { !items[$0].hasFailed } ?? due[0]
                return .send(items[first].fact, more: min(due.count - 1, Self.mostMore))
            }
            for place in due {
                if items[place].hasFailed { items[place].isDone = true } else { items[place].look = now + (Self.stillness - absence.idle) }
            }
        }
        return open().map { items[$0].look }.min().map { .wait(until: $0) }
    }

    /// Something was sent, whatever became of it. By then the relay has counted it.
    mutating func sent(at now: Instant) { free = now + Self.pause }
}
