/// A request as the screen shows it.
public struct RequestCard: Identifiable, Equatable, Sendable {
    public let id: RequestID
    public let request: PermissionRequest
    public internal(set) var kind: CardKind

    public init(id: RequestID, request: PermissionRequest, kind: CardKind) {
        self.id = id
        self.request = request
        self.kind = kind
    }
}

extension [RequestCard] {
    /// Where one of `source` comes in. Never before the one in front, then those of this Mac before those of servers, for they can be here in any number;
    /// and of the servers each has its turn, so that one with many does not hide the others.
    func place(for source: AgentSource) -> Int {
        guard let front = firstIndex(where: \.kind.isAnswerable) else { return count }
        var turns: [String: Int] = [:]
        func turn(_ computer: String?) -> Int { computer.map { 1 + turns[$0, default: 0] } ?? 0 }
        for card in self where card.kind.isAnswerable { if let computer = card.request.source.computer { turns[computer, default: 0] += 1 } }
        let mine = turn(source.computer)
        turns = [:]
        for (index, card) in enumerated() where card.kind.isAnswerable {
            let theirs = turn(card.request.source.computer)
            if index > front, theirs > mine { return index }
            if let computer = card.request.source.computer { turns[computer, default: 0] += 1 }
        }
        return count
    }

    /// From the order they stand in to that in which they are shown, the front one first. A request stays in front until it is over, whatever comes
    /// in behind it. What only tells something stands behind all that can still be answered: in front it would hide a request until its time is up.
    public var inOrderOfShowing: [RequestCard] { filter(\.kind.isAnswerable) + filter { !$0.kind.isAnswerable } }
}

public enum CardKind: Equatable, Sendable {
    case answerable(deadline: ContinuousClock.Instant)
    /// No buttons: the asker has already been let go.
    case notice(NoticeReason)

    var isAnswerable: Bool { if case .answerable = self { true } else { false } }
}
