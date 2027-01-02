import Core
import Foundation
import SystemWatch
import VisibleText

/// One look at all processes of the CLI, the conversations they hold and what the list says of these.
struct AntigravityLook: SessionLooking {
    let programs: any RunningPrograms
    var now: () -> Date = { .now }
    /// The last that was seen of each, for the moments when the list is locked, and to know since when it is as it is.
    private var last: [String: Session] = [:]
    private var ends: TurnEnds

    /// `stopped` hears of each turn that is seen to end by an error.
    init(programs: any RunningPrograms, now: @escaping () -> Date = { .now }, stopped: @escaping (TurnStop) -> Void = { _ in }) {
        self.programs = programs
        self.now = now
        ends = TurnEnds(stopped: stopped)
    }

    mutating func look() -> Look {
        let running = programs.running("agy")
        // A conversation is open where its lock is held. The files stay behind, so only the open ones count, and nobody here tries the lock.
        var held: [URL: [String: Int32]] = [:]
        for program in running {
            for lock in programs.openFiles(of: program.id) where lock.pathExtension == "lock" && lock.deletingLastPathComponent().lastPathComponent == "presence" {
                let list = lock.deletingLastPathComponent().deletingLastPathComponent().appending(path: "conversation_summaries.db", directoryHint: .notDirectory)
                held[list, default: [:]][lock.deletingPathExtension().lastPathComponent] = program.id
            }
        }
        var sessions: [String: Session] = [:], isBusy = false, hasFailed = false
        for (list, holders) in held {
            do {
                for conversation in try ConversationList(database: OwnDatabase(file: list)).read(Set(holders.keys)) {
                    let session = session(conversation, holders[conversation.id] ?? 0)
                    sessions[conversation.id] = session
                    if !ends.follow(session, after: last[conversation.id], beside: list) { isBusy = true }
                }
            } catch .busy {
                isBusy = true
                sessions.merge(last.filter { holders[$0.key] == $0.value.processID }) { new, _ in new }
            } catch { hasFailed = true }
        }
        last = sessions
        ends.forget(except: sessions.keys)
        let shown = sessions.values.sorted { $0.id.value < $1.id.value }
        let report: SourceReport = !shown.isEmpty ? .sessions(shown) : hasFailed ? .failing(.unreadable) : .nothing
        return Look(report, processes: Set(running.map(\.id)), files: Set(held.keys.map(\.log)), isIncomplete: isBusy)
    }

    private func session(_ conversation: Conversation, _ holder: Int32) -> Session {
        let title = conversation.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let before = last[conversation.id]
        let since: Date = switch before?.activity {
        case conversation.activity?: before?.since ?? now()
        case nil: min(conversation.changed ?? now(), now())
        default: now()
        }
        return Session(
            id: SessionID(source: .antigravity, value: conversation.id),
            name: (title.isEmpty ? conversation.folder.lastPathComponent : title).visibleInLine,
            folder: conversation.folder, activity: conversation.activity, since: since, processID: holder, isBackground: conversation.isBackground
        )
    }
}
