import Core

/// Finds the turns that end between two looks, and tells of those that an error has ended.
struct TurnEnds {
    /// How each session was at the last look. One whose turn was over before anybody looked is in the marks of the app.
    private var before: [SessionID: Session] = [:]
    private let stopped: (TurnStop) -> Void

    init(stopped: @escaping (TurnStop) -> Void) { self.stopped = stopped }

    /// `ending` tells how the last turn of a session ended. Asked once for each end that is seen.
    mutating func follow(_ sessions: [Session], ending: (SessionID) -> TurnEnding?) {
        for session in sessions where session.activity == .idle {
            // A turn may begin and end between two looks: then only its end is another one.
            guard let last = before[session.id], last.activity != .idle || last.since < session.since else { continue }
            if let cause = ending(session.id)?.stop() { stopped(TurnStop(session: session.id, moment: session.since, cause: cause)) }
        }
        before = Dictionary(sessions.map { ($0.id, $0) }) { $1 }
    }
}
