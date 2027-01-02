/// What a source can say at a given moment. Every report stands for the whole, not for a change to it.
///
/// An empty list never stands for "could not read": that is `failing`.
public enum SourceReport: Equatable, Sendable {
    /// The app is not on this Mac, or nothing is running in it. Either is normal.
    case nothing
    case sessions([Session])
    /// The app is there and cannot be read. `showing` is what could be read all the same.
    case failing(FailureReason, showing: [Session] = [])

    public var sessions: [Session] {
        switch self {
        case .nothing: []
        case .sessions(let sessions), .failing(_, let sessions): sessions
        }
    }

    /// The same of the source, with these in the place of its sessions.
    func showing(_ sessions: [Session]) -> SourceReport {
        switch self {
        case .nothing: .nothing
        case .sessions: .sessions(sessions)
        case .failing(let reason, _): .failing(reason, showing: sessions)
        }
    }
}

public enum FailureReason: Equatable, Sendable {
    /// The system does not let us in.
    case noAccess
    /// What is there cannot be understood, as after a change of the app's format.
    case unreadable
}

/// Where sessions come from. Being without its app is no failure of a source.
public protocol SessionSource: Sendable {
    var source: AgentSource { get }
    func reports() -> AsyncStream<SourceReport>
}
