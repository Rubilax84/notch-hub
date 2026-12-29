import Foundation
import Observation
import Quarantine

/// The cards of what was just moved, one after the other. Each stands until the user has decided, or until its time is up.
@MainActor @Observable
final class QuarantineCards {
    /// How long one stands when nobody touches it. The thing stays in the closed notch and in the list.
    static let time = Duration.seconds(60)

    struct Card: Equatable {
        /// Another one for each time it is shown.
        let id: UUID
        let thing: QuarantinedThing
    }

    private(set) var card: Card?
    /// Those that a card is still to be shown for, the oldest first.
    @ObservationIgnored private var queue: [String] = []
    /// The card has gone by itself: the hub closes, and nobody has seen it.
    @ObservationIgnored private var wentUnseen = false
    @ObservationIgnored private var expiry: Task<Void, Never>?
    @ObservationIgnored private let sleep: @Sendable (Duration) async throws -> Void

    init(sleep: @escaping @Sendable (Duration) async throws -> Void) { self.sleep = sleep }

    func add(_ ids: [String]) { queue += ids }
    func remove(_ id: String) { queue.removeAll { $0 == id } }

    /// Whether a card has just gone by itself. Told once.
    func takeUnseen() -> Bool {
        defer { wentUnseen = false }
        return wentUnseen
    }

    /// What is to stand now: the first of the queue that is still there.
    func next(of things: [QuarantinedThing]) -> QuarantinedThing? {
        queue.removeAll { id in !things.contains { $0.id == id } }
        return queue.first.flatMap { id in things.first { $0.id == id } }
    }

    /// `onEnd`: its time is up, and the next may come.
    func show(_ thing: QuarantinedThing?, onEnd: @escaping () -> Void) {
        let isSame = thing?.id == card?.thing.id
        card = thing.map { Card(id: isSame ? card!.id : UUID(), thing: $0) }
        if !isSame { expire(onEnd: onEnd) }
    }

    /// It stands for as long as it takes.
    func hold() { expiry?.cancel() }

    func expire(onEnd: @escaping () -> Void) {
        expiry?.cancel()
        guard let card else { return }
        expiry = Task { [sleep] in
            guard (try? await sleep(Self.time)) != nil, !Task.isCancelled, self.card?.id == card.id else { return }
            wentUnseen = true
            queue.removeFirst()
            onEnd()
        }
    }
}
