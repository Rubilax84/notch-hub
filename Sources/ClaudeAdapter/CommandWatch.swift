import Core
import Dispatch
import Foundation
import SystemWatch

/// Commands that go on after Claude's answer. In a terminal Claude writes "shell" into its file meanwhile, in its app it writes "idle".
struct CommandWatch {
    /// Once a command is over Claude mostly goes on by itself with what came of it. Until then its turn is not told as done.
    static let grace = DispatchTimeInterval.seconds(5)
    /// Each command is run by a shell that first reads what Claude has kept there.
    private static let mark = "/shell-snapshots/"

    private struct Trace {
        let turn: Date
        /// `nil` while a command runs.
        var until: DispatchTime?
    }

    private let processes: any ChildFinding
    private var traces: [Int32: Trace] = [:]
    /// The commands that run now: their end is told by the system.
    private(set) var running: Set<Int32> = []

    init(_ processes: any ChildFinding) { self.processes = processes }

    /// Sessions with a command that still runs are in the background. Tells also when to look again, if nothing happens before.
    mutating func follow(_ readings: [FolderReading], at now: DispatchTime) -> (readings: [FolderReading], next: DispatchTime?) {
        var traces: [Int32: Trace] = [:]
        running = []
        let followed = readings.map { reading in
            var reading = reading
            reading.sessions = reading.sessions.mapValues { session in
                guard session.activity == .idle, let trace = trace(of: session, at: now) else { return session }
                traces[session.processID] = trace
                return session.inBackground
            }
            return reading
        }
        self.traces = traces
        return (followed, traces.values.compactMap(\.until).min())
    }

    private mutating func trace(of session: Session, at now: DispatchTime) -> Trace? {
        let commands = processes.children(of: session.processID).filter { processes.wasStarted($0, withArgumentContaining: Self.mark) }
        running.formUnion(commands)
        if !commands.isEmpty { return Trace(turn: session.since) }
        guard var last = traces[session.processID], last.turn == session.since else { return nil }
        let until = last.until ?? now + Self.grace
        last.until = until
        return now < until ? last : nil
    }
}

private extension Session {
    var inBackground: Session {
        Session(id: id, name: name, folder: folder, activity: .background, since: since, processID: processID, link: link, isBackground: isBackground, profile: profile)
    }
}
