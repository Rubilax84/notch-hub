import Core

/// Finds the turns that end between two looks, and tells of those that an error has ended.
struct TurnEnds {
    /// Those that worked or waited at the last look. One that was over before anybody looked is in the marks of the app.
    private var open: Set<SessionID> = []
    private let stopped: (TurnStop) -> Void

    init(stopped: @escaping (TurnStop) -> Void) { self.stopped = stopped }

    /// `ending` tells how the last turn of a session ended. Asked once for each end that is seen.
    mutating func follow(_ sessions: [Session], ending: (SessionID) -> TurnEnding?) {
        for session in sessions where session.activity == .idle && open.contains(session.id) {
            if let cause = ending(session.id)?.stop() { stopped(TurnStop(session: session.id, moment: session.since, cause: cause)) }
        }
        open = Set(sessions.filter { $0.activity != .idle }.map(\.id))
    }
}
