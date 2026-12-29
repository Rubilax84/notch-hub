/// Remembers which sessions finished a turn that the user has not looked at yet.
public struct SessionTracker: Equatable, Sendable {
    public private(set) var sessions: [Session] = []
    public private(set) var finished: Set<Session.ID> = []

    public init() {}

    public mutating func update(_ latest: [Session]) {
        let before = Dictionary(sessions.map { ($0.id, $0.activity) }, uniquingKeysWith: { first, _ in first })
        for session in latest {
            switch session.activity {
            case .idle where before[session.id] == .working || before[session.id] == .background:
                finished.insert(session.id)
            case .working, .waiting, .background:
                finished.remove(session.id)
            case .idle, .unknown:
                break
            }
        }
        finished.formIntersection(latest.map(\.id))
        sessions = latest
    }

    public mutating func markSeen() {
        finished.removeAll()
    }
}
