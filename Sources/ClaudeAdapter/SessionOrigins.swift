import Foundation
import SystemWatch

/// How the processes of sessions came to be. It takes several questions to the system for each, and the files are read again with every change of
/// a session. But nothing of it changes for as long as a process runs, so each is asked about once.
struct SessionOrigins {
    struct Origin {
        /// Tells it from a later one with the same id.
        let start: Date
        /// The hub has started it itself, or through another program.
        let isFromHub: Bool
        /// It was started to print one answer and end.
        let isPrinting: Bool
    }

    private static let printing: Set = ["-p", "--print"]

    private let processes: any ProcessInspecting
    private let hub: Int32
    private var known: [Int32: Origin] = [:]

    init(processes: any ProcessInspecting, hub: Int32) { (self.processes, self.hub) = (processes, hub) }

    /// `nil` when there is no such process.
    mutating func origin(of process: Int32) -> Origin? {
        guard let start = processes.startTime(of: process) else { return nil }
        if let origin = known[process], origin.start == start { return origin }
        let origin = Origin(
            start: start, isFromHub: processes.lineage(of: process).dropFirst().contains(hub), isPrinting: processes.wasStarted(process, withAnyOf: Self.printing)
        )
        known[process] = origin
        return origin
    }

    /// Of all others nobody will ask again.
    mutating func keep(only processes: Set<Int32>) { known = known.filter { processes.contains($0.key) } }
}
