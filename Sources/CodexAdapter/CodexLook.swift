import Core
import Foundation
import SystemWatch

/// One look at all Codex processes and the rollouts they hold.
struct CodexLook: SessionLooking {
    /// The hub's own hook. Codex starts it as it does a command, and it asks for leave before one.
    static let hooks: Set = ["notch-hook", "notch-hook-claude"]

    let programs: any RunningPrograms
    let commands: any CommandFinding
    let asks: CodexAsks
    private var rollouts: [URL: Rollout] = [:]
    private var names = ThreadNames()
    private var ends: TurnEnds

    /// `stopped` hears of each turn that is seen to end by an error.
    init(programs: any RunningPrograms, commands: any CommandFinding = SystemProcessInspector(), asks: CodexAsks = CodexAsks(), stopped: @escaping (TurnStop) -> Void = { _ in }) {
        (self.programs, self.commands, self.asks) = (programs, commands, asks)
        ends = TurnEnds(stopped: stopped)
    }

    mutating func look() -> Look {
        let running = programs.running("codex"), terminals = running.filter(\.hasTerminal)
        var held: [URL: RunningProgram] = [:]
        for program in running {
            for file in programs.openFiles(of: program.id) where Self.isRollout(file) { held[file] = program }
        }
        rollouts = rollouts.filter { held[$0.key] != nil }
        var waiting: Set<Int32> = []
        let read = held.map { file, holder in
            var rollout = rollouts[file] ?? Rollout(file)
            rollout.readOn()
            rollouts[file] = rollout
            let waitsSince = waitsSince(rollout, in: holder)
            if waitsSince != nil { waiting.insert(holder.id) }
            return HeldRollout(
                holder: holder, head: rollout.head, title: rollout.head.flatMap { names.name(of: $0.id, besides: file) } ?? "",
                isJustBegun: rollout.isJustBegun, isWorking: rollout.isWorking, since: rollout.since, waitsSince: waitsSince
            )
        }
        let report = HeldRollouts(source: .codex, terminals: terminals).report(of: read)
        ends.follow(report.sessions) { Self.latest(of: $0, in: rollouts)?.ending }
        return Look(report, processes: Set(running.map(\.id)), parents: waiting, files: Set(held.keys))
    }

    private func waitsSince(_ rollout: Rollout, in holder: RunningProgram) -> Date? {
        guard rollout.isWorking, let id = rollout.head?.id else { return nil }
        return asks.waiting(SessionID(source: .codex, value: id), signs: [rollout.since, rollout.lastResult, commands.latestCommand(of: holder.id, besides: Self.hooks)])
    }

    /// One session may be in two files: the later one tells how it is, as in `HeldRollouts`.
    private static func latest(of session: SessionID, in rollouts: [URL: Rollout]) -> Rollout? {
        rollouts.values.filter { $0.head?.id == session.value }.max { $0.since < $1.since }
    }

    private static func isRollout(_ file: URL) -> Bool {
        file.pathExtension == "jsonl" && file.lastPathComponent.hasPrefix("rollout-") && file.pathComponents.contains("sessions") && file.isOwnFile
    }
}
