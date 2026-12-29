import Core
import Foundation
import SystemWatch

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
        let read = held.map { file, holder in
            var rollout = rollouts[file] ?? Rollout(file)
            rollout.readOn()
            rollouts[file] = rollout
            return HeldRollout(
                holder: holder, head: rollout.head, title: rollout.head.flatMap { names.name(of: $0.id, besides: file) } ?? "",
                isJustBegun: rollout.isJustBegun, isWorking: rollout.isWorking, since: rollout.since
            )
        }
        let report = HeldRollouts(source: .codex, terminals: terminals).report(of: read)
        return Look(report, processes: Set(running.map(\.id)), files: Set(held.keys))
    }

    private static func isRollout(_ file: URL) -> Bool {
        file.pathExtension == "jsonl" && file.lastPathComponent.hasPrefix("rollout-") && file.pathComponents.contains("sessions") && file.isOwnFile
    }
}
