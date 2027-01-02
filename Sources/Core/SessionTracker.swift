import Foundation

/// A turn that was seen to end, and whose result the user has not put away.
public struct FinishedTurn: Equatable, Sendable {
    public let ended: Date
    /// The user has not looked at the hub since.
    public var isNews: Bool
    /// Why it was stopped, `nil` for one that came to its end.
    public let cause: StopCause?

    public init(ended: Date, isNews: Bool, cause: StopCause? = nil) {
        self.ended = ended
        self.isNews = isNews
        self.cause = cause
    }
}

/// Remembers which sessions finished a turn or were stopped in one, until the user puts its result away or the session goes on.
public struct SessionTracker {
    public private(set) var sessions: [Session] = []
    public private(set) var finished: [Session.ID: FinishedTurn] = [:]
    /// The questions that turns have ended with, while they are open.
    public private(set) var asked: [Session.ID: OpenQuestion] = [:]
    /// Those that worked when they were last told of, and are not told of now: what became of their turns is seen when they are back.
    /// The connection to a server may be lost for as long as this Mac sleeps.
    private var unheard: [Session.ID: Session] = [:]
    private var marks: TurnMarks
    private var stops = StopNotes()
    private var questions = NextSteps() { didSet { findAsked() } }

    public init(marks: TurnMarks = TurnMarks()) { self.marks = marks }

    public mutating func update(_ latest: [Session], at now: Date = .now) {
        defer { marks.store() }
        let before = Self.speakers(of: sessions), speakers = Self.speakers(of: latest)
        for (id, session) in speakers {
            switch session.activity {
            case .idle: settle(session, after: before[id] ?? lastHeard(of: session), at: now)
            case .working, .waiting, .background:
                finished[id] = nil
                marks.reopen(session)
            case .unknown:
                break
            }
        }
        finished = finished.filter { speakers[$0.key] != nil }
        remember(before, without: speakers)
        sessions = latest
        questions.follow(speakers, after: before, at: now)
    }

    /// The work of a session that is told of again. Whoever began it anew, or rests since before that work, did not end it.
    private func lastHeard(of session: Session) -> Session? {
        unheard[session.id].flatMap { $0.processID == session.processID && $0.since <= session.since ? $0 : nil }
    }

    private mutating func remember(_ before: [Session.ID: Session], without speakers: [Session.ID: Session]) {
        unheard = unheard.filter { speakers[$0.key] == nil }
        for (id, session) in before where speakers[id] == nil && session.activity.isWork { unheard[id] = session }
        guard unheard.count > TurnMarks.most else { return }
        let latest = Dictionary(grouping: unheard.values) { $0.id.source.computer }.values.flatMap { $0.sorted { $0.since > $1.since }.prefix(TurnMarks.most) }
        unheard = Dictionary(uniqueKeysWithValues: latest.map { ($0.id, $0) })
    }

    /// A turn was stopped or broken off. Its end may be known already, or a list still has to tell of it.
    public mutating func stop(_ stop: TurnStop, at now: Date = .now) {
        stops.add(stop)
        guard let session = Self.speakers(of: sessions)[stop.session], session.activity == .idle else { return }
        settle(session, after: nil, at: now)
        marks.store()
    }

    /// An agent has asked what to do next. It is open once its turn is over.
    public mutating func ask(_ step: NextStep) { questions.add(step) }

    /// The user has answered elsewhere, or will not. It can be had back until the next turn.
    public mutating func putAway(_ step: NextStep) { questions.putAway(step) }
    public var hasPutAway: Bool { questions.hasPutAway }
    public mutating func bringBack() { questions.bringBack() }

    /// The results and questions stay, and are no news any more.
    public mutating func markSeen() {
        for id in finished.keys { finished[id]?.isNews = false }
        questions.markSeen(asked.keys)
    }

    /// The user is done with the result of the turn that ended then. A later one is not what they have seen.
    public mutating func clear(_ id: Session.ID, ended: Date, at now: Date = .now) {
        guard finished[id]?.ended == ended, let session = Self.speakers(of: sessions)[id] else { return }
        finished[id] = nil
        stops.forget(id)
        marks.note(session, ended: ended, isCleared: true, at: now)
        marks.store()
    }

    private mutating func findAsked() {
        asked = questions.isEmpty ? [:] : Self.speakers(of: sessions).compactMapValues(questions.open)
    }

    private mutating func settle(_ session: Session, after last: Session?, at now: Date) {
        // One that left a command running was over when only that still ran.
        let end = last.flatMap { $0.activity == .background ? $0.since : nil } ?? session.since, stop = stops.stop(of: session.id, ended: end)
        if stop?.isByUser == true { return leaveNothing(of: session, at: now) }
        let turn = turn(of: session, after: last, stoppedBy: stop?.cause)
        finished[session.id] = turn
        if let turn { marks.note(session, ended: turn.ended, isCleared: false, cause: turn.cause, at: now) }
    }

    /// The user has broken its turn off. That is as good as put away, also when the same turn is told of again.
    private mutating func leaveNothing(of session: Session, at now: Date) {
        finished[session.id] = nil
        questions.forget(session.id)
        marks.note(session, ended: session.since, isCleared: true, at: now)
    }

    private func turn(of session: Session, after last: Session?, stoppedBy cause: StopCause?) -> FinishedTurn? {
        func turn(isNews: Bool, _ cause: StopCause?) -> FinishedTurn { FinishedTurn(ended: session.since, isNews: isNews, cause: cause) }
        if let last, last.activity.isWork {
            return marks.isCleared(session, workingSince: last.since) ? nil : turn(isNews: true, cause)
        }
        if let known = finished[session.id] {
            let before = known.ended == session.since ? known.cause : nil
            return turn(isNews: known.isNews || cause != nil && cause != before, cause ?? before)
        }
        if let mark = marks.open(session) { return turn(isNews: false, mark.cause) } // from the last run, or a line was lost
        return cause.map { turn(isNews: true, $0) } // so short that no list told of it, but the agent did
    }

    /// A session that is open in two places does what it does in either: the busier one speaks, and of two alike the later.
    private static func speakers(of sessions: [Session]) -> [Session.ID: Session] {
        Dictionary(sessions.map { ($0.id, $0) }) { ($0.activity.weight, $0.since) < ($1.activity.weight, $1.since) ? $1 : $0 }
    }
}

extension Session.Activity {
    var isWork: Bool { self == .working || self == .background }
}

private extension Session.Activity {
    var weight: Int {
        switch self {
        case .working, .background: 2
        case .waiting: 1
        case .idle, .unknown: 0
        }
    }
}
