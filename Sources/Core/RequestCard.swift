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

public enum CardKind: Equatable, Sendable {
    case answerable(deadline: ContinuousClock.Instant)
    /// No buttons: the asker has already been let go.
    case notice(NoticeReason)
}
