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
    /// From the order they came in to that in which they are shown, the front one first. A request stays in front until it is over, whatever comes
    /// in behind it. What only tells something stands behind all that can still be answered: in front it would hide a request until its time is up.
    public var inOrderOfShowing: [RequestCard] { filter(\.kind.isAnswerable) + filter { !$0.kind.isAnswerable } }
}

public enum CardKind: Equatable, Sendable {
    case answerable(deadline: ContinuousClock.Instant)
    /// No buttons: the asker has already been let go.
    case notice(NoticeReason)

    var isAnswerable: Bool { if case .answerable = self { true } else { false } }
}
