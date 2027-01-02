/// The sessions whose turn has only just ended. Each is told as it was for a moment longer: whether its turn came to its end by itself is said by a hook
/// of the agent, which is started only after the end stands in the list. Without that moment each turn that was broken off would first be "Done".
struct FreshEnds<Instant: InstantProtocol> where Instant.Duration == Duration {
    /// A hook of Claude is heard less than a tenth of a second after the end, on a Mac with little to do.
    static var patience: Duration { .milliseconds(500) }

    /// One session may be open in two places at once.
    private struct Place: Hashable {
        let session: Session.ID
        let processID: Int32
    }

    private struct Told {
        let session: Session
        /// It rests in truth, and is told so from then on.
        var until: Instant?
    }

    private var told: [Place: Told] = [:]

    /// What is to be told of these now, and when to ask again if no other list comes before.
    mutating func follow(_ sessions: [Session], at now: Instant) -> (sessions: [Session], next: Instant?) {
        let before = told
        told = [:]
        let shown = sessions.map { session in
            let place = Place(session: session.id, processID: session.processID), latest = Self.told(session, after: before[place], at: now)
            told[place] = latest
            return latest.session
        }
        return (shown, told.values.compactMap(\.until).min())
    }

    private static func told(_ session: Session, after last: Told?, at now: Instant) -> Told {
        guard session.activity == .idle, let last, last.session.activity.isWork else { return Told(session: session) }
        let until = last.until ?? now.advanced(by: patience)
        return now < until ? Told(session: last.session, until: until) : Told(session: session)
    }
}
