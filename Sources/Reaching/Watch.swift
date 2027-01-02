import PhoneWords
import Presence

/// What is to be told on the phone, and when. Knows no clock: `next` tells when to ask again.
///
/// Whoever waits is told of once, when the user is away or goes away. What has gone wrong is told of only if they were away when it did. What is not told
/// again, or not yet, `Told` knows.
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
        /// `nil` while the list does not tell.
        var began: Double?
        /// When to look whether the user is away.
        var look: Instant
        /// It was told, or never will be. Kept for as long as it is so, or it would be taken for a new one.
        var isDone = false

        var why: PhoneFact.Why? { if case .failed(let why) = fact.matter { why } else { nil } }

        func isOf(_ notice: Notice) -> Bool { about == notice.about && hasFailed == notice.hasFailed }

        /// It is not so any more, or the list tells of another one. A card has come a moment before the list, and says nothing of that.
        func isOver(in all: [Notice]) -> Bool {
            let mine = all.filter(isOf), times = mine.compactMap(\.began)
            guard let began, !times.isEmpty else { return mine.isEmpty }
            return !times.contains { Told.isSame($0, began) }
        }
    }

    enum Step: Equatable {
        case send(PhoneFact, more: Int)
        case wait(until: Instant)
    }

    private var items: [Item] = []
    private var free: Instant?
    private(set) var told: Told

    init(told: Told = Told()) { self.told = told }

    static func isAway(_ absence: Absence) -> Bool { absence.isLocked || absence.idle >= stillness }

    /// `new` of `all` that is so now has just come to be so. Whoever waits is waited for, new or not, unless they were told of: so nobody is lost by a new
    /// start of the app or of a connection. What has gone wrong has to be new, for the user may have seen it, and so has a wait of which nobody tells when
    /// it began.
    mutating func hear(new: [Notice], all: [Notice], at now: Instant, isAway: () -> Bool) {
        items.removeAll { $0.isOver(in: all) }
        for notice in all where (notice.isCard || notice.began != nil && !notice.hasFailed || new.contains(notice)) && !items.contains(where: { $0.isOf(notice) }) {
            items.append(Item(about: notice.about, hasFailed: notice.hasFailed, fact: notice.fact, look: notice.hasFailed ? now + Self.patience : look(notice.about, from: now + Self.patience), isDone: notice.hasFailed && !isAway()))
        }
        for place in items.indices {
            let heard = all.filter(items[place].isOf)
            // The card that said what it waits with may be gone before it is told, while the agent still waits with the same.
            let fact = heard.first { $0.fact.matter != .waits(nil) }?.fact ?? items[place].fact
            items[place].fact = fact.titled(asIn: heard.map(\.fact) + [items[place].fact])
            guard items[place].began == nil, let began = heard.compactMap(\.began).first else { continue }
            items[place].began = began
            if items[place].hasFailed { continue }
            if items[place].isDone { told.learn(items[place].about, began: began) } else { items[place].isDone = told.hasWait(of: items[place].about, began: began) }
        }
    }

    /// When to look for whoever waits, and not while the session rests.
    private func look(_ about: String, from moment: Instant) -> Instant { max(moment, told.restEnds(of: about) ?? moment) }

    /// The screen was locked: who locks it is going, or is back at once. It was open until now, so whatever input there was before was somebody's who is
    /// at the Mac.
    mutating func lock(at now: Instant, idle: () -> Duration) {
        if !told.isEmpty { told.heardInput(idle(), before: now) }
        for place in items.indices where !items[place].hasFailed { items[place].look = look(items[place].about, from: now + Self.patience) }
    }

    /// `nil` when there is nothing to wait for. What it gives to send is not given again. Whether the user is away is asked only when something is due.
    mutating func next(at now: Instant, _ absence: () -> Absence, isWanted: (PhoneFact) -> Bool) -> Step? {
        func open() -> [Int] { items.indices.filter { !items[$0].isDone && isWanted(items[$0].fact) } }
        let due = open().filter { items[$0].look <= now }
        if !due.isEmpty {
            if let free, now < free { return .wait(until: free) }
            let absence = absence()
            // On a locked screen input is no sign of anybody who can read it.
            if !absence.isLocked { told.heardInput(absence.idle, before: now) }
            if Self.isAway(absence) {
                let untold = due.filter { !items[$0].hasFailed || !told.hasFailure(of: items[$0].about, items[$0].why) }
                for place in due { items[place].isDone = true }
                untold.forEach { tell(items[$0], at: now) }
                if let first = untold.first(where: { !items[$0].hasFailed }) ?? untold.first { return .send(items[first].fact, more: min(untold.count - 1, Self.mostMore)) }
            } else {
                for place in due {
                    if items[place].hasFailed { items[place].isDone = true } else { items[place].look = now + (Self.stillness - absence.idle) }
                }
            }
        }
        return open().map { items[$0].look }.min().map { .wait(until: $0) }
    }

    private mutating func tell(_ item: Item, at now: Instant) {
        if item.hasFailed { told.tell(failureOf: item.about, item.why, at: now) } else { told.tell(waitOf: item.about, began: item.began, at: now) }
    }

    /// Something was sent, whatever became of it. By then the relay has counted it.
    mutating func sent(at now: Instant) { free = now + Self.pause }
}
