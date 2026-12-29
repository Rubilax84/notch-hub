import Core
import Foundation
import SystemWatch
import VisibleText

/// What is known of a rollout that a running Codex holds open.
struct HeldRollout {
    let holder: RunningProgram
    /// `nil` when it cannot be made out, or has just begun.
    let head: Rollout.Head?
    let title: String
    let isJustBegun: Bool
    let isWorking: Bool
    /// By the clock of the computer it lies on, as the start of the holder.
    let since: Date
    /// By how many seconds this Mac is ahead of that clock.
    var lag = 0.0

    /// By the clock of this Mac. A time beyond all reason would end the app when it is put into words.
    var shownSince: Date { Date(timeIntervalSince1970: min(max(since.timeIntervalSince1970 + lag, 0), 1e11)) }
}

/// Which sessions there are, by the processes and what they hold: the same rules for this Mac and for a server.
struct HeldRollouts {
    let source: AgentSource
    /// All that run in one, also those that hold nothing.
    let terminals: [RunningProgram]

    func report(of rollouts: [HeldRollout]) -> SourceReport {
        var latest: [String: (session: Session, since: Date)] = [:], isSomeUnreadable = false
        for rollout in rollouts {
            guard let head = rollout.head else {
                isSomeUnreadable = isSomeUnreadable || !rollout.isJustBegun
                continue
            }
            guard let session = session(rollout, head) else { continue }
            // One session may be in two files: the later one tells how it is.
            if latest[head.id].map({ $0.since < rollout.since }) ?? true { latest[head.id] = (session, rollout.since) }
        }
        let shown = latest.values.map(\.session).sorted { $0.id.value < $1.id.value }
        return !shown.isEmpty ? .sessions(shown) : isSomeUnreadable ? .failing(.unreadable) : .nothing
    }

    private func session(_ rollout: HeldRollout, _ head: Rollout.Head) -> Session? {
        let holder = rollout.holder
        let isWorking = rollout.isWorking && rollout.since >= holder.started // a turn from before was cut off with its process
        // The service keeps a session for a while after its terminal has been closed, and does not tell.
        let mayBeLeftOver = holder.isOnItsOwn && !holder.hasTerminal
        if mayBeLeftOver, !isWorking, terminals.isEmpty { return nil }
        let folder = URL(filePath: head.folder, directoryHint: .isDirectory)
        return Session(
            id: SessionID(source: source, value: head.id), name: (rollout.title.isEmpty ? folder.lastPathComponent : rollout.title).visibleInLine,
            folder: folder, activity: isWorking ? .working : .idle, since: rollout.shownSince,
            // With one terminal open it is that one. With more nobody can tell which.
            processID: mayBeLeftOver && terminals.count == 1 ? terminals[0].id : holder.id,
            isBackground: !head.isForTheUser
        )
    }
}
