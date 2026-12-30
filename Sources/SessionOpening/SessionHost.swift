import Core

/// Whose window a session is seen in. An agent starts sessions of others that run behind it and have no window of their own:
/// what they do is told in the session that has started them, and so on up to the one the user has begun.
struct SessionHost {
    /// A process and those that have started it, the nearest first.
    let lineage: (Int32) -> [Int32]

    func host(of session: Session, among sessions: [Session]) -> Session {
        guard session.link == nil, session.id.source.computer == nil else { return session }
        let here = Dictionary(grouping: sessions.filter { $0.id.source.computer == nil }, by: \.processID)
        let starters = lineage(session.processID).filter { $0 != session.processID }.compactMap { here[$0] }
        return starters.last.flatMap { $0.first { $0.link != nil } ?? $0.first } ?? session
    }
}
