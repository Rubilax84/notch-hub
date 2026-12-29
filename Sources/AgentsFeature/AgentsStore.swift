import Core
import NotchShell
import Observation
import SwiftUI

/// Sessions as the screen shows them, from all sources together.
@MainActor @Observable
public final class AgentsStore {
    private var tracker = SessionTracker()
    private var reports: [AgentSource: SourceReport] = [:]
    /// Whether the list has the sessions too that a program has started for itself.
    public var showsBackground = false { didSet { if showsBackground != oldValue { onChange() } } }
    /// Whether the list has the sessions too in which nothing happens. One that has just ended is news until it was seen.
    public var showsIdle = false { didSet { if showsIdle != oldValue { onChange() } } }
    @ObservationIgnored private let onChange: () -> Void

    public init(onChange: @escaping () -> Void) {
        self.onChange = onChange
    }

    public var rows: [SessionRow] {
        let shown = tracker.sessions
            .filter { showsBackground || !$0.isBackground || $0.activity == .waiting } // whoever waits for the user is never hidden
            .filter { showsIdle || $0.activity != .idle || tracker.finished.contains($0.id) }
        let isMixed = Set(shown.map(\.id.source.name)).count > 1
        return shown
            .map { SessionRow(session: $0, isFinished: tracker.finished.contains($0.id), namesAgent: isMixed) }
            .sorted { ($0.status.rank, $1.session.since, $0.session.id.value, $0.session.id.source.key) < ($1.status.rank, $0.session.since, $1.session.id.value, $1.session.id.source.key) }
    }

    /// Sources that are there and cannot be read, by name.
    var failures: [(source: AgentSource, reason: FailureReason)] {
        reports
            .compactMap { source, report in if case .failing(let reason, _) = report { (source, reason) } else { nil } }
            .sorted { $0.source.key < $1.source.key }
    }

    func session(_ id: SessionID?) -> Session? { tracker.sessions.first { $0.id == id } }

    /// Runs for as long as the source has something to say.
    public func follow(_ source: some SessionSource) async {
        for await report in source.reports() {
            set(report, of: source.source)
        }
    }

    /// It is not asked any more: what it had to show goes.
    public func forget(_ source: AgentSource) { set(nil, of: source) }

    private func set(_ report: SourceReport?, of source: AgentSource) {
        withAnimation(Motion.change) {
            reports[source] = report
            tracker.update(reports.values.flatMap(\.sessions))
        }
        onChange()
    }

    public func markSeen() {
        tracker.markSeen()
        onChange()
    }
}

public struct SessionRow: Identifiable, Equatable {
    public enum Status: Equatable, CaseIterable, Sendable {
        case waiting, working, background, finished, idle, unknown

        var rank: Int { Self.allCases.firstIndex(of: self)! }
    }

    /// One session may be open in two places at once.
    public struct ID: Hashable {
        let session: SessionID
        let processID: Int32
    }

    public let session: Session
    public let status: Status
    /// Whose session it is and where, as far as that is a question.
    let whose: String?
    /// It is on another computer: there is nothing here to open.
    var isElsewhere: Bool { session.id.source.computer != nil }
    public var id: ID { ID(session: session.id, processID: session.processID) }

    init(session: Session, isFinished: Bool, namesAgent: Bool = false) {
        self.session = session
        whose = session.id.source.distinction(amongSeveral: namesAgent)
        status = switch session.activity {
        case .waiting: .waiting
        case .working: .working
        case .background: .background
        case .idle: isFinished ? .finished : .idle
        case .unknown: .unknown
        }
    }
}
