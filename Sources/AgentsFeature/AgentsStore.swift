import Core
import NotchShell
import Observation
import SwiftUI

/// Sessions as the screen shows them, from all sources together.
@MainActor @Observable
public final class AgentsStore {
    private var tracker: SessionTracker
    private var reports: [AgentSource: SourceReport] = [:]
    /// Whether the list has the sessions too that a program has started for itself.
    public var showsBackground = false { didSet { if showsBackground != oldValue { onChange() } } }
    /// Whether the list has the sessions too in which nothing happens. One whose result was not put away is among them in any case.
    public var showsIdle = false { didSet { if showsIdle != oldValue { onChange() } } }
    private var windows: SessionWindows
    @ObservationIgnored private let onChange: () -> Void
    @ObservationIgnored private let limitEnds: (Session) -> Date?

    /// `hasWindow` tells whether a session can be brought to the front. It is asked once for each. `marks` has the results of the last run.
    /// `limitEnds` tells when a session that a limit has stopped can go on, `nil` where nobody knows.
    public init(
        marks: TurnMarks = TurnMarks(), hasWindow: @escaping (Session) -> Bool = { _ in true }, limitEnds: @escaping (Session) -> Date? = { _ in nil },
        onChange: @escaping () -> Void
    ) {
        self.limitEnds = limitEnds
        tracker = SessionTracker(marks: marks)
        windows = SessionWindows(hasWindow)
        self.onChange = onChange
    }

    public var rows: [SessionRow] { rows(of: wanted.filter { showsIdle || !isResting($0) }) }
    /// Those in which nothing happens and that the list leaves out. The page has them, or the hub would say nothing of them at all.
    var resting: [SessionRow] { showsIdle ? [] : rows(of: wanted.filter(isResting)) }

    /// Those too that the list leaves out.
    public var all: [Session] { tracker.sessions }
    private var wanted: [Session] { tracker.sessions.filter { showsBackground || !$0.isBackground || $0.activity == .waiting } } // whoever waits for the user is never hidden
    private func isResting(_ session: Session) -> Bool { session.activity == .idle && tracker.finished[session.id] == nil && tracker.asked[session.id] == nil }

    private func rows(of sessions: [Session]) -> [SessionRow] {
        let isMixed = Set(wanted.map(\.id.source.name)).count > 1
        return sessions
            .map { session in
                let finished = tracker.finished[session.id]
                return SessionRow(
                    session: session, finished: finished, question: tracker.asked[session.id], namesAgent: isMixed, hasWindow: windows.has(session),
                    limitEnds: finished?.cause == .tooManyRequests ? limitEnds(session) : nil
                )
            }
            .sorted { ($0.status.rank, $1.session.since, $0.session.id.value, $0.session.id.source.key) < ($1.status.rank, $0.session.since, $1.session.id.value, $1.session.id.source.key) }
    }

    /// Sources that are there and cannot be read, by name.
    var failures: [(source: AgentSource, reason: FailureReason)] {
        reports
            .compactMap { source, report in if case .failing(let reason, _) = report { (source, reason) } else { nil } }
            .sorted { $0.source.key < $1.source.key }
    }

    /// Whether the agent has a session on this Mac, of whatever kind. `nil` where that cannot be told.
    public func hasSession(of agent: String) -> Bool? {
        let mine = reports.filter { $0.key.name == agent && $0.key.computer == nil }.values
        if mine.contains(where: { !$0.sessions.isEmpty }) { return true }
        return mine.isEmpty || mine.contains { if case .failing = $0 { true } else { false } } ? nil : false
    }

    /// Whether an agent does something now, here or on a server, also in a session that the list leaves out, or a command it has started still runs.
    /// One that waits for the user does nothing until they come.
    public var isAtWork: Bool { tracker.sessions.contains { $0.activity == .working || $0.activity == .background } }

    func hasWindow(_ session: Session) -> Bool { windows.has(session) }
    /// A click did not find its window. That is said until it was seen, and it is no button any more.
    var missed: Session? { windows.missed }

    func miss(_ session: Session) {
        windows.miss(session)
        onChange()
    }

    func session(_ id: SessionID?) -> Session? { tracker.sessions.first { $0.id == id } }

    /// Runs for as long as the source has something to say.
    public func follow(_ source: some SessionSource) async {
        for await report in source.reports() {
            set(report, of: source.source)
        }
    }

    /// Runs for as long as somebody tells of turns that were stopped.
    public func follow(_ stops: AsyncStream<TurnStop>) async {
        for await stop in stops {
            withAnimation(Motion.change) { tracker.stop(stop) }
            onChange()
        }
    }

    /// Runs for as long as somebody tells of what agents ask at the end of a turn.
    public func follow(_ questions: AsyncStream<NextStep>) async {
        for await step in questions {
            withAnimation(Motion.change) { tracker.ask(step) }
            onChange()
        }
    }

    /// It is not asked any more: what it had to show goes.
    public func forget(_ source: AgentSource) { set(nil, of: source) }

    private func set(_ report: SourceReport?, of source: AgentSource) {
        withAnimation(Motion.change) {
            reports[source] = report
            let sessions = reports.values.flatMap(\.sessions)
            windows.follow(sessions)
            tracker.update(sessions)
        }
        onChange()
    }

    public func markSeen() {
        tracker.markSeen()
        windows.markSeen()
        onChange()
    }

    /// Questions that were put away and could still be answered.
    var hasClosed: Bool { tracker.hasPutAway }

    func showClosed() {
        withAnimation(Motion.change) { tracker.bringBack() }
        onChange()
    }

    /// The user has gone to the session. Its question is answered there, or not: it is not to be told of here any more.
    func went(to session: Session) {
        if tracker.asked[session.id] != nil { clear(rows.filter { $0.session.id == session.id }) }
    }

    /// The user is done with what these rows tell, as they were drawn: one that has something newer to tell by now stays.
    func clear(_ rows: [SessionRow]) {
        withAnimation(Motion.change) {
            for row in rows {
                row.finished.map { tracker.clear(row.session.id, ended: $0.ended) }
                row.question.map { tracker.putAway($0.step) }
            }
        }
        onChange()
    }
}

public struct SessionRow: Identifiable, Equatable, Sendable {
    public enum Status: Equatable, CaseIterable, Sendable {
        case waiting, asking, working, background, stopped, finished, idle, unknown

        var rank: Int { Self.allCases.firstIndex(of: self)! }
    }

    /// One session may be open in two places at once.
    public struct ID: Hashable, Sendable {
        let session: SessionID
        let processID: Int32
    }

    public let session: Session
    public let status: Status
    /// The turn whose result it still shows, while nothing else happens in it.
    let finished: FinishedTurn?
    /// What it has asked at the end of its turn. One that was stopped has not come to that.
    let question: OpenQuestion?
    /// Whose session it is and where, as far as that is a question.
    let whose: String?
    /// It shows something that the user can be done with.
    var hasResult: Bool { finished != nil || question != nil }
    /// The user has not looked at the hub since it came.
    var isNews: Bool { question?.isNews ?? finished?.isNews ?? false }
    /// It is on another computer.
    var isElsewhere: Bool { session.id.source.computer != nil }
    /// A click can bring it to the front.
    let opens: Bool
    /// When the limit that has stopped it is over.
    let limitEnds: Date?
    public var id: ID { ID(session: session.id, processID: session.processID) }

    init(session: Session, finished: FinishedTurn?, question: OpenQuestion? = nil, namesAgent: Bool = false, hasWindow: Bool = true, limitEnds: Date? = nil) {
        self.session = session
        self.limitEnds = limitEnds
        self.finished = session.activity == .idle ? finished : nil
        let isStopped = session.activity == .idle && finished?.cause != nil
        self.question = isStopped ? nil : question
        opens = hasWindow && session.id.source.computer == nil
        whose = session.id.source.distinction(amongSeveral: namesAgent)
        let asks = !isStopped && question != nil
        status = switch session.activity {
        case .background where asks, .idle where asks: .asking
        case .waiting: .waiting
        case .working: .working
        case .background: .background
        case .idle: finished.map { $0.cause == nil ? .finished : .stopped } ?? .idle
        case .unknown: .unknown
        }
    }
}
