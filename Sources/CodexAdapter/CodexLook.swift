import Core
import Foundation
import SystemWatch

/// One look at all Codex processes and the rollouts they hold.
struct CodexLook: SessionLooking {
    let programs: any RunningPrograms
    let commands: any CommandFinding
    let asks: CodexAsks
    private var rollouts: [URL: Rollout] = [:]
    private var names = ThreadNames()

    init(programs: any RunningPrograms, commands: any CommandFinding = SystemProcessInspector(), asks: CodexAsks = CodexAsks()) {
        (self.programs, self.commands, self.asks) = (programs, commands, asks)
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
        return Look(report, processes: Set(running.map(\.id)), parents: waiting, files: Set(held.keys))
    }

    /// Since when the session waits for leave. Nothing tells of an answer, but what follows it can be seen: the command begins, the result of what was
    /// refused or is over is written down, or the turn ends. What was seen once holds: the command may be over before its result is there.
    private func waitsSince(_ rollout: Rollout, in holder: RunningProgram) -> Date? {
        guard let id = rollout.head?.id, let asked = asks.open(id) else { return nil }
        let isOver = !rollout.isWorking || [rollout.since, rollout.lastResult, commands.latestCommand(of: holder.id)].contains { $0.map { $0 > asked } ?? false }
        guard isOver else { return asked }
        asks.close(id, asked: asked)
        return nil
    }

    private static func isRollout(_ file: URL) -> Bool {
        file.pathExtension == "jsonl" && file.lastPathComponent.hasPrefix("rollout-") && file.pathComponents.contains("sessions") && file.isOwnFile
    }
}
