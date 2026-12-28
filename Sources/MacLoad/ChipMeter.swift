import LoadCore

/// Power of the chip's parts, how busy graphics are, and how fast the cores run. It stands after `CoreMeter`, whose kinds of cores it completes.
struct ChipMeter: Instrument {
    private static let graphics = "GPUPH"

    private let report: () -> ChipReport?
    private let clocks: ClockTable
    private let kinds: [CoreLayout.Kind]
    private var energies: [String: EnergyCounter] = [:]
    private var states: (last: [String: [String: Int64]], time: Double)?

    /// What of this chip stays the same for as long as the Mac runs.
    private struct Facts: Sendable {
        let kinds: [CoreLayout.Kind]
        let clocks: ClockTable
        let channels: ChipReporter.Channels
    }

    private static let facts = Kept<Facts> {
        let kinds = CoreLayout.kinds()
        return ChipReporter.Channels(isWanted: { name in
            ChipPart(channel: name) != nil || name == graphics || kinds.contains { StateChange.isCore(name, of: $0.letter) }
        }).map { Facts(kinds: kinds, clocks: .ofThisMac(), channels: $0) }
    }

    init?() {
        guard let meter = Self.facts.use({ facts in
            ChipReporter(facts.channels).map { Self(clocks: facts.clocks, kinds: facts.kinds, report: $0.read) }
        }) else { return nil }
        self = meter
    }

    init(clocks: ClockTable, kinds: [CoreLayout.Kind], report: @escaping () -> ChipReport?) {
        self.clocks = clocks
        self.kinds = kinds
        self.report = report
    }

    mutating func read(into sample: inout LoadSample, at time: Double) {
        guard let report = report() else { return }
        sample.power = power(report.energies, at: time)
        let before = states.flatMap { time - $0.time <= longestInterval ? $0.last : nil }
        let now = Dictionary(report.states.map { ($0.name, Dictionary($0.ticks.map { ($0.state, $0.ticks) }, uniquingKeysWith: +)) }, uniquingKeysWith: { a, _ in a })
        states = (now, time)
        let changes = report.states.map { StateChange($0, since: before?[$0.name]) }
        if let graphics = changes.first(where: { $0.name == Self.graphics }) { sample.graphics = graphics.use }
        for index in sample.cores.indices {
            guard let kind = kinds.first(where: { $0.name == sample.cores[index].name }) else { continue }
            sample.cores[index].frequency = clocks.frequency(of: changes.filter { StateChange.isCore($0.name, of: kind.letter) })
        }
    }

    private mutating func power(_ energies: [ChipReport.Energy], at time: Double) -> Figure<ChipPower> {
        // A chip made of two dies has each part twice.
        var parts: [ChipPart: [Double?]] = [:], stalled: Set<ChipPart> = []
        for energy in energies {
            guard let part = ChipPart(channel: energy.name), let joules = energy.joules else { continue }
            parts[part, default: []].append(self.energies[energy.name, default: EnergyCounter()].take(joules, writtenAt: energy.time, readAt: time))
            if self.energies[energy.name]?.isStalled(at: time) == true { stalled.insert(part) }
        }
        stalled.forEach { parts[$0] = nil }
        guard !parts.isEmpty else { return .missing }
        func watts(_ part: ChipPart) -> Double? {
            guard let dies = parts[part], !dies.contains(nil) else { return nil }
            return dies.reduce(0) { $0 + ($1 ?? 0) }
        }
        let power = ChipPower(processor: watts(.processor), graphics: watts(.graphics), neuralEngine: watts(.neuralEngine), memory: watts(.memory))
        let isProcessorAwaited = parts[.processor] != nil && power.processor == nil
        return isProcessorAwaited || power == ChipPower() ? .pending : .known(power)
    }
}

private enum ChipPart: Hashable {
    case processor, graphics, neuralEngine, memory

    init?(channel: String) {
        switch channel.withoutDie {
        case "CPU Energy": self = .processor
        case "GPU Energy": self = .graphics
        case let name where name.isNumbered("ANE"): self = .neuralEngine
        case let name where name.isNumbered("DRAM"): self = .memory
        default: return nil
        }
    }
}

private extension StringProtocol {
    /// A chip of several dies puts their number in front: `DIE_1_CPU Energy`.
    var withoutDie: SubSequence { hasPrefix("DIE_") ? dropFirst(4).drop(while: \.isNumber).dropFirst() : self[...] }

    /// The word alone or with a number after it.
    func isNumbered(_ word: String) -> Bool { hasPrefix(word) && dropFirst(word.count).allSatisfy(\.isNumber) }
}

extension ChipReport.Energy {
    /// The unit differs between the channels of one chip. In one we do not know the value means nothing.
    var joules: Double? {
        switch unit.filter({ !$0.isWhitespace }) {
        case "mJ": Double(value) / 1e3
        case "uJ", "µJ": Double(value) / 1e6
        case "nJ": Double(value) / 1e9
        default: nil
        }
    }
}

/// Turns one growing counter into watts.
struct EnergyCounter {
    private var last: (joules: Double, time: Double)?
    private var watts: Double?
    /// When the last value was first read.
    private var seen = 0.0

    /// macOS has stopped to write it down, sometimes for minutes: there is nothing to wait for.
    func isStalled(at now: Double) -> Bool { last != nil && now - seen > longestInterval }

    /// The chip writes its counters down a moment before or after they are read, so the power goes by its times, not by ours.
    /// `nil` until there is a second one.
    mutating func take(_ joules: Double, writtenAt time: Double, readAt now: Double) -> Double? {
        if let last, time <= last.time {
            // Nothing new yet: the last figure holds for a while.
            if now - last.time > longestInterval { watts = nil }
        } else {
            watts = last.flatMap { last in
                time - last.time <= longestInterval && joules >= last.joules ? (joules - last.joules) / (time - last.time) : nil
            }
            last = (joules, time)
            seen = now
        }
        return watts
    }
}

/// How long something was in each of its states between two samples.
struct StateChange {
    let name: String
    /// `nil` when it cannot be told.
    let ticks: [(state: String, ticks: Int64)]?

    init(_ now: ChipReport.States, since before: [String: Int64]?) {
        name = now.name
        let change = before.map { before in now.ticks.map { ($0.state, $0.ticks - (before[$0.state] ?? 0)) } }
        // Less than before: the counter has started anew.
        ticks = change.flatMap { change in change.allSatisfy { $0.1 >= 0 } && change.contains { $0.1 > 0 } ? change : nil }
    }

    /// Without those in which nothing is done.
    var working: [(state: String, ticks: Int64)]? { ticks?.filter { !["IDLE", "OFF", "DOWN"].contains($0.state) } }

    var use: Figure<Double> {
        guard let ticks, let working else { return .pending }
        return .known(Double(working.reduce(0) { $0 + $1.ticks }) / Double(ticks.reduce(0) { $0 + $1.ticks }))
    }

    /// `PCPU3` and, where there are several dies or clusters, `DIE_1_PCPU03`.
    static func isCore(_ name: String, of kind: Character) -> Bool {
        let name = name.withoutDie
        return name.isNumbered("\(kind)CPU") && name.last?.isNumber == true
    }
}
