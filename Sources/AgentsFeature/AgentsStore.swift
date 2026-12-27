import Core
import NotchShell
import Observation
import SwiftUI

/// Sessions as the screen shows them.
@MainActor @Observable
public final class AgentsStore {
    private var tracker = SessionTracker()
    @ObservationIgnored private let onSignal: (HubSignal) -> Void

    public init(onSignal: @escaping (HubSignal) -> Void) {
        self.onSignal = onSignal
    }

    public var rows: [SessionRow] {
        tracker.sessions
            .map { SessionRow(session: $0, isFinished: tracker.finished.contains($0.id)) }
            .sorted { ($0.status.rank, $1.session.since, $0.id) < ($1.status.rank, $0.session.since, $1.id) }
    }

    public var signal: HubSignal { HubSignal(rows.map(\.status)) }

    /// Runs for as long as the source has something to say.
    public func follow(_ source: some SessionSource) async {
        for await sessions in source.snapshots() {
            withAnimation(.smooth(duration: 0.32)) { tracker.update(sessions) }
            onSignal(signal)
        }
    }

    public func markSeen() {
        tracker.markSeen()
        onSignal(signal)
    }
}

public struct SessionRow: Identifiable, Equatable {
    public enum Status: Equatable, CaseIterable, Sendable {
        case waiting, working, finished, idle, unknown

        var rank: Int { Self.allCases.firstIndex(of: self)! }
    }

    public let session: Session
    public let status: Status
    public var id: Session.ID { session.id }

    init(session: Session, isFinished: Bool) {
        self.session = session
        status = switch session.activity {
        case .waiting: .waiting
        case .working: .working
        case .idle: isFinished ? .finished : .idle
        case .unknown: .unknown
        }
    }
}

extension HubSignal {
    /// The most urgent status speaks for all.
    init(_ statuses: [SessionRow.Status]) {
        let order: [(SessionRow.Status, HubSignal.State, String)] = [
            (.waiting, .waiting, "waiting for you"), (.working, .working, "working"), (.finished, .finished, "finished"),
        ]
        for (status, state, words) in order {
            let count = statuses.count { $0 == status }
            if count > 0 {
                self.init(state: state, count: count, label: "\(count) \(count == 1 ? "session" : "sessions") \(words)")
                return
            }
        }
        self.init(state: .quiet, count: 0, label: "Notch Hub, nothing is running")
    }
}
