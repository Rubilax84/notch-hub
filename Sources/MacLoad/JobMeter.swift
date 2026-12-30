import LoadCore

/// What keeps the processor busy and what has the most memory, by name.
struct JobMeter: Instrument {
    struct Reader {
        var processes: () -> [ProcessFacts]?
        /// Time on the processor of everything together, in seconds, also of what the kernel does not tell about.
        var allTime: () -> Double?
        var name: (ProcessFacts) -> String
        var project: (ProcessFacts) -> String?
    }

    /// How much of a new second counts. Without it the list would be in another order each time.
    private static let weight = 0.5
    /// Less than this is not worth a line: with one digit behind the point it would read 0.0.
    private static let least = 0.05
    private static let system = Job.ID(process: 0, start: 0)

    private let reader: Reader
    private let cores: Double
    private var last: (processes: [Int32: ProcessFacts], allTime: Double?, time: Double)?
    private var shares: [Job.ID: Double] = [:]

    init(cores: Int = Sysctl.number("hw.logicalcpu") ?? 1, reader: Reader = .ofThisMac()) {
        self.cores = Double(cores)
        self.reader = reader
    }

    mutating func read(into sample: inout LoadSample, at time: Double) {
        guard let facts = reader.processes() else { return last = nil }
        let tree = JobTree(facts)
        if let (root, memory) = tree.largest() {
            sample.memoryHolder = .known(MemoryHolder(name: reader.name(root), project: reader.project(root), bytes: memory))
        }
        let allTime = reader.allTime()
        let before = last
        let now = Dictionary(facts.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        last = (now, allTime, time)
        guard let before, time > before.time, time - before.time <= longestInterval else {
            shares = [:]
            sample.jobs = .pending
            return
        }
        let seconds = time - before.time
        var used: [Job.ID: Double] = [:], roots: [Job.ID: ProcessFacts] = [:]
        // A job that rests for a second stays in the list, and fades. Of all others that do nothing nobody has to know what they belong to.
        for id in shares.keys {
            if let root = now[id.process], root.start == id.start { (used[id], roots[id]) = (0, root) }
        }
        for (process, spent) in Self.spent(by: now, since: before.processes) where spent > 0 {
            let root = tree.root(of: process), id = Job.ID(process: root.id, start: root.start)
            used[id, default: 0] += spent
            roots[id] = root
        }
        if let all = allTime, let allBefore = before.allTime { used[Self.system] = max(all - allBefore - used.values.reduce(0, +), 0) }
        shares = Dictionary(uniqueKeysWithValues: used.map { id, spent in
            let share = min(spent / seconds, cores)
            return (id, shares[id].map { $0 + (share - $0) * Self.weight } ?? share)
        })
        sample.jobs = .known(heaviest(roots))
    }

    private func heaviest(_ roots: [Job.ID: ProcessFacts]) -> [Job] {
        shares.filter { $0.value >= Self.least }
            .sorted { ($1.value, $0.key.process) < ($0.value, $1.key.process) }
            .prefix(Job.limit)
            .map { id, share in
                guard let root = roots[id] else { return Job(id: id, name: "macOS and others", share: share) }
                return Job(id: id, name: reader.name(root), project: reader.project(root), share: share)
            }
    }

    /// Time on the processor since the last look. A child that has ended has passed all of its time on to its parent,
    /// also what was counted already: that is taken off again.
    private static func spent(by now: [Int32: ProcessFacts], since before: [Int32: ProcessFacts]) -> [(process: ProcessFacts, time: Double)] {
        func isStillThere(_ process: ProcessFacts) -> Bool { now[process.id]?.start == process.start }
        var counted: [Int32: Double] = [:]
        for gone in before.values where !isStillThere(gone) {
            var heir = before[gone.parent], steps = 0
            while let next = heir, !isStillThere(next), steps < before.count { (heir, steps) = (before[next.parent], steps + 1) }
            if let heir { counted[heir.id, default: 0] += gone.total }
        }
        return now.values.map { process in
            guard let earlier = before[process.id], earlier.start == process.start else { return (process, process.total) }
            return (process, max(process.total - earlier.total - counted[process.id, default: 0], 0))
        }
    }
}
