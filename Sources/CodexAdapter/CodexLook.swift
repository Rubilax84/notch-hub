import Core
import Foundation
import SystemWatch
import VisibleText

/// One look at all Codex processes and the rollouts they hold.
struct CodexLook: SessionLooking {
    let programs: any RunningPrograms
    private var rollouts: [URL: Rollout] = [:]
    private var names = ThreadNames()

    init(programs: any RunningPrograms) { self.programs = programs }

    mutating func look() -> Look {
        let running = programs.running("codex"), terminals = running.filter(\.hasTerminal)
        var held: [URL: RunningProgram] = [:]
        for program in running {
            for file in programs.openFiles(of: program.id) where Self.isRollout(file) { held[file] = program }
        }
        rollouts = rollouts.filter { held[$0.key] != nil }
        var sessions: [String: Session] = [:], unreadable = false
        for (file, holder) in held {
            rollouts[file, default: Rollout(file)].readOn()
            guard let rollout = rollouts[file] else { continue }
            guard let head = rollout.head else {
                unreadable = unreadable || !rollout.isJustBegun
                continue
            }
            let isWorking = rollout.isWorking && rollout.since >= holder.started // a turn from before was cut off with its process
            // The service keeps a session for a while after its terminal has been closed, and does not tell.
            let mayBeLeftOver = holder.isOnItsOwn && !holder.hasTerminal
            if mayBeLeftOver, !isWorking, terminals.isEmpty { continue }
            let folder = URL(filePath: head.folder, directoryHint: .isDirectory)
            let title = names.name(of: head.id, besides: file) ?? ""
            let session = Session(
                id: SessionID(source: .codex, value: head.id), name: (title.isEmpty ? folder.lastPathComponent : title).visibleInLine,
                folder: folder, activity: isWorking ? .working : .idle, since: rollout.since,
                // With one terminal open it is that one. With more nobody can tell which.
                processID: mayBeLeftOver && terminals.count == 1 ? terminals[0].id : holder.id,
                isBackground: !head.isForTheUser
            )
            // One session may be in two files: the later one tells how it is.
            if sessions[head.id].map({ $0.since < session.since }) ?? true { sessions[head.id] = session }
        }
        let shown = sessions.values.sorted { $0.id.value < $1.id.value }
        let report: SourceReport = !shown.isEmpty ? .sessions(shown) : unreadable ? .failing(.unreadable) : .nothing
        return Look(report, processes: Set(running.map(\.id)), files: Set(held.keys))
    }

    private static func isRollout(_ file: URL) -> Bool {
        file.pathExtension == "jsonl" && file.lastPathComponent.hasPrefix("rollout-") && file.pathComponents.contains("sessions") && file.isOwnFile
    }
}
