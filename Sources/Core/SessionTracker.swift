import Foundation

/// A turn that was seen to end, and whose result the user has not put away.
public struct FinishedTurn: Equatable, Sendable {
    public let ended: Date
    /// The user has not looked at the hub since.
    public var isNews: Bool

    public init(ended: Date, isNews: Bool) {
        self.ended = ended
        self.isNews = isNews
    }
}

/// Remembers which sessions finished a turn, until the user puts its result away or the session goes on.
public struct SessionTracker {
    public private(set) var sessions: [Session] = []
    public private(set) var finished: [Session.ID: FinishedTurn] = [:]
    private var marks: TurnMarks

    public init(marks: TurnMarks = TurnMarks()) { self.marks = marks }

    public mutating func update(_ latest: [Session], at now: Date = .now) {
        let before = Self.speakers(of: sessions), speakers = Self.speakers(of: latest)
        for (id, session) in speakers {
            switch session.activity {
            case .idle:
                finished[id] = turn(of: session, after: before[id])
                if finished[id] != nil { marks.note(session, ended: session.since, isCleared: false, at: now) }
            case .working, .waiting, .background:
                finished[id] = nil
                marks.reopen(session)
            case .unknown:
                break
            }
        }
        finished = finished.filter { speakers[$0.key] != nil }
        sessions = latest
    }

    /// The results stay, and are no news any more.
    public mutating func markSeen() {
        for id in finished.keys { finished[id]?.isNews = false }
    }

    /// The user is done with the result of the turn that ended then. A later one is not what they have seen.
    public mutating func clear(_ id: Session.ID, ended: Date, at now: Date = .now) {
        guard finished[id]?.ended == ended, let session = Self.speakers(of: sessions)[id] else { return }
        finished[id] = nil
        marks.note(session, ended: ended, isCleared: true, at: now)
    }

    private func turn(of session: Session, after last: Session?) -> FinishedTurn? {
        if let last, last.activity.isWork {
            return marks.isCleared(session, workingSince: last.since) ? nil : FinishedTurn(ended: session.since, isNews: true)
        }
        if let known = finished[session.id] { return FinishedTurn(ended: session.since, isNews: known.isNews) }
        return marks.isOpen(session) ? FinishedTurn(ended: session.since, isNews: false) : nil // from the last run, or a line was lost
    }

    /// A session that is open in two places does what it does in either: the busier one speaks, and of two alike the later.
    private static func speakers(of sessions: [Session]) -> [Session.ID: Session] {
        Dictionary(sessions.map { ($0.id, $0) }) { ($0.activity.weight, $0.since) < ($1.activity.weight, $1.since) ? $1 : $0 }
    }
}

private extension Session.Activity {
    var isWork: Bool { self == .working || self == .background }

    var weight: Int {
        switch self {
        case .working, .background: 2
        case .waiting: 1
        case .idle, .unknown: 0
        }
    }
}
