import Foundation
import HubKit
import NotchShell
import Observation
import Quarantine
import SwiftUI

/// The quarantine as the screen shows it, and the way of a click back to its keeper.
@MainActor @Observable
public final class QuarantineStore {
    /// What has become of a click on "Put back".
    enum Step: Equatable { case sending, failed }

    /// `nil` when there is nobody who keeps one.
    private(set) var shelf: QuarantineShelf?
    /// Not only silent: there is none on this Mac.
    private(set) var isKeeperMissing = false
    /// Those the user has done nothing about and has not seen in the list.
    private(set) var news: Set<String> = []
    /// Something was told of that is not in the quarantine.
    private(set) var hasWord = false
    /// The user is done with all that is in it.
    private(set) var isPutAway = false
    private let cards: QuarantineCards
    var card: QuarantineCards.Card? { cards.card }
    private(set) var steps: [String: Step] = [:]

    /// Those that were there before, or were told of.
    @ObservationIgnored private var known: Set<String>?
    @ObservationIgnored private var gate = ClickGate<String>()
    @ObservationIgnored private let seen: QuarantineSeen
    @ObservationIgnored private let keeper: any QuarantineKeeper
    @ObservationIgnored private let now: () -> ContinuousClock.Instant
    @ObservationIgnored private let onChange: () -> Void

    /// `putAway` has what the user is done with.
    public convenience init(keeper: any QuarantineKeeper, putAway: PutAway = PutAway(), onChange: @escaping () -> Void) {
        self.init(keeper: keeper, putAway: putAway, now: { .now }, sleep: { try await Task.sleep(for: $0) }, onChange: onChange)
    }

    init(
        keeper: any QuarantineKeeper, putAway: PutAway = PutAway(), now: @escaping () -> ContinuousClock.Instant, sleep: @escaping @Sendable (Duration) async throws -> Void,
        onChange: @escaping () -> Void
    ) {
        self.keeper = keeper
        seen = QuarantineSeen(putAway)
        self.now = now
        cards = QuarantineCards(sleep: sleep)
        self.onChange = onChange
    }

    /// Works until it is cancelled.
    public func follow() async {
        let events = keeper.events() // before the first look, so that a change between the two is not lost
        await look()
        for await event in events {
            await look()
            if event == .notice { announce() }
        }
        cards.hold()
    }

    /// Asked also when the hub is opened: some of it changes without a word.
    func look() async {
        let latest = await keeper.look()
        guard !Task.isCancelled else { return }
        isKeeperMissing = latest == nil && !keeper.isHere
        let ids = Set(latest?.things.map(\.id) ?? [])
        news = news.intersection(ids).union(known.map { ids.subtracting($0) } ?? []) // what is there at first is no news
        if known == nil, latest != nil { known = ids }
        steps = steps.filter { ids.contains($0.key) }
        if let latest { seen.settle(latest) }
        withAnimation(Motion.change) { (shelf, isPutAway) = (latest, latest.map(seen.covers) ?? false) }
        refresh()
    }

    // MARK: What the view reports

    /// It has been laid out anew, or stands on another display.
    func moved() { gate.changed(at: now()) }
    func pressed(on thing: QuarantinedThing) { gate.pressed(on: thing.digest, at: now()) }
    func pressEnded() { gate.pressEnded() }

    /// The hub was open and is closed.
    func closed() {
        guard !cards.takeUnseen(), card == nil else { return }
        (news, hasWord) = ([], false)
        known?.formUnion(shelf?.things.map(\.id) ?? [])
        onChange()
    }

    /// The user is done with all that is there now. It stays in quarantine.
    func putAway() {
        guard let shelf else { return }
        seen.put(shelf)
        (news, hasWord) = ([], false)
        known?.formUnion(shelf.things.map(\.id))
        withAnimation(Motion.change) { isPutAway = true }
        onChange()
    }

    func takeBack() {
        seen.takeBack()
        withAnimation(Motion.change) { isPutAway = false }
        onChange()
    }

    /// It stays where it is.
    func leave(_ thing: QuarantinedThing) {
        guard gate.takesClick(on: thing.digest, at: now()) else { return }
        settle(thing.id)
    }

    /// `thing` as it stood on the screen: if it is another by now, nothing happens to it.
    func putBack(_ thing: QuarantinedThing) {
        guard gate.takesClick(on: thing.digest, at: now()), canPutBack(thing), steps[thing.id] != .sending else { return }
        steps[thing.id] = .sending
        cards.hold() // the card stands until it is known what became of it
        onChange()
        Task {
            let isBack = await keeper.putBack(thing)
            steps[thing.id] = isBack ? nil : .failed
            if isBack { settle(thing.id) } else { cards.expire { [weak self] in self?.refresh() } }
            await look()
        }
    }

    func canPutBack(_ thing: QuarantinedThing) -> Bool {
        shelf?.puttingBack == .possible && shelf?.things.contains(thing) == true && !thing.isTaken
    }

    // MARK: Cards

    private func announce() {
        let new = shelf?.things.map(\.id).filter { known?.contains($0) == false } ?? []
        if new.isEmpty { // told of, and not moved: it may be in a place that the user was done with
            hasWord = true
            seen.forgetLeft()
            isPutAway = false
        }
        known?.formUnion(new)
        news.formUnion(new)
        cards.add(new)
        refresh()
    }

    private func settle(_ id: String) {
        known?.insert(id)
        news.remove(id)
        cards.remove(id)
        refresh()
    }

    private func refresh() {
        let next = cards.next(of: shelf?.things ?? [])
        if next != card?.thing {
            gate.changed(at: now())
            withAnimation(Motion.change) { cards.show(next) { [weak self] in self?.refresh() } }
        }
        onChange()
    }
}
