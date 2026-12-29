import Foundation
import HubKit
import NotchShell
import Observation
import Quarantine
import SwiftUI

/// The quarantine as the screen shows it, and the way of a click back to its keeper.
@MainActor @Observable
public final class QuarantineStore {
    /// How long a card stands when nobody touches it. The thing stays in the closed notch and in the list.
    static let cardTime = Duration.seconds(60)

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
    private(set) var card: Card?
    private(set) var steps: [String: Step] = [:]

    struct Card: Equatable {
        /// Another one for each time it is shown.
        let id: UUID
        let thing: QuarantinedThing
    }

    /// Those that a card is still to be shown for, the oldest first.
    @ObservationIgnored private var queue: [String] = []
    /// Those that were there before, or were told of.
    @ObservationIgnored private var known: Set<String>?
    /// The card has gone by itself: the hub closes, and nobody has seen it.
    @ObservationIgnored private var wentUnseen = false
    @ObservationIgnored private var expiry: Task<Void, Never>?
    @ObservationIgnored private var gate = ClickGate<String>()
    @ObservationIgnored private let seen: QuarantineSeen
    @ObservationIgnored private let keeper: any QuarantineKeeper
    @ObservationIgnored private let now: () -> ContinuousClock.Instant
    @ObservationIgnored private let sleep: @Sendable (Duration) async throws -> Void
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
        self.sleep = sleep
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
        expiry?.cancel()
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
        defer { wentUnseen = false }
        guard !wentUnseen, card == nil else { return }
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

    /// It stays where it is.
    func leave(_ thing: QuarantinedThing) {
        guard gate.takesClick(on: thing.digest, at: now()) else { return }
        settle(thing.id)
    }

    /// `thing` as it stood on the screen: if it is another by now, nothing happens to it.
    func putBack(_ thing: QuarantinedThing) {
        guard gate.takesClick(on: thing.digest, at: now()), canPutBack(thing), steps[thing.id] != .sending else { return }
        steps[thing.id] = .sending
        expiry?.cancel() // the card stands until it is known what became of it
        onChange()
        Task {
            let isBack = await keeper.putBack(thing)
            steps[thing.id] = isBack ? nil : .failed
            if isBack { settle(thing.id) } else { expire() }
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
        queue += new
        refresh()
    }

    private func settle(_ id: String) {
        known?.insert(id)
        news.remove(id)
        queue.removeAll { $0 == id }
        refresh()
    }

    /// The first of the queue that is still there stands as the card.
    private func refresh() {
        let things = shelf?.things ?? []
        queue.removeAll { id in !things.contains { $0.id == id } }
        let next = queue.first.flatMap { id in things.first { $0.id == id } }
        if next != card?.thing {
            gate.changed(at: now())
            let isSame = next?.id == card?.thing.id
            withAnimation(Motion.change) { card = next.map { Card(id: isSame ? card!.id : UUID(), thing: $0) } }
            if !isSame { expire() }
        }
        onChange()
    }

    private func expire() {
        expiry?.cancel()
        guard let card else { return }
        expiry = Task { [sleep] in
            guard (try? await sleep(Self.cardTime)) != nil, !Task.isCancelled, self.card?.id == card.id else { return }
            wentUnseen = true
            queue.removeFirst()
            refresh()
        }
    }
}
