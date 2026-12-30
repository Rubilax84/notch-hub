/// Finds the job a process belongs to: the process that stands at its beginning.
///
/// An app is one job with all its helpers. In a terminal, and for an agent, a job is what was started as one command:
/// there each command has a session of its own, or stands below a shell that has. Shells, and what only starts something else, are passed over.
struct JobTree {
    private static let shells: Set<String> = ["sh", "bash", "zsh", "fish", "dash", "ksh", "csh", "tcsh", "login"]
    /// A process that has done less than this itself and has one child only stands in for that child.
    private static let idle = 0.1

    private let processes: [Int32: ProcessFacts]
    private let children: [Int32: Int]

    init(_ facts: [ProcessFacts]) {
        processes = Dictionary(facts.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        children = facts.reduce(into: [:]) { $0[$1.parent, default: 0] += 1 }
    }

    /// The job that has the most memory, with all that belongs to it.
    func largest() -> (root: ProcessFacts, memory: UInt64)? {
        var jobs: [Int32: (root: ProcessFacts, memory: UInt64)] = [:]
        for process in processes.values where process.memory > 0 {
            let root = root(of: process)
            jobs[root.id, default: (root, 0)].memory += process.memory
        }
        return jobs.values.max { ($0.memory, $1.root.id) < ($1.memory, $0.root.id) }
    }

    func root(of process: ProcessFacts) -> ProcessFacts {
        var line = [process]
        // Ids that were used again could close a circle.
        while let next = above(line[line.count - 1]), !line.contains(where: { $0.id == next.id }) { line.append(next) }
        return line.last { !isStandIn($0) } ?? process
    }

    private func above(_ process: ProcessFacts) -> ProcessFacts? {
        if let owner = process.owner { return processes[owner] }
        return processes[process.parent].flatMap { $0.session == process.session ? $0 : nil }
    }

    private func isStandIn(_ process: ProcessFacts) -> Bool {
        Self.shells.contains(process.command.drop { $0 == "-" }.lowercased()) || (children[process.id] == 1 && process.time < Self.idle)
    }
}
