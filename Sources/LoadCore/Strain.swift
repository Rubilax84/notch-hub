/// Why the Mac chokes. The most serious first.
public enum Strain: CaseIterable, Sendable {
    case heat
    /// There is none left.
    case memoryOut
    case memory, work
}

public struct StrainSigns: Equatable, Sendable {
    public enum Heat: Comparable, Sendable {
        case nominal
        /// The fans can be heard; the Mac is as fast as ever.
        case fair
        /// macOS slows the Mac down.
        case serious
    }

    /// From here on there is far more to do than the cores can.
    static let tooMuch = 2.5
    /// Half of the cores: a load that may be on its way up.
    static let busy = 0.5

    public var heat: Heat
    public var memory: MemoryPressure
    /// How many wait for a core or have one, for each core there is. An average of the last minute.
    public var load: Double

    public init(heat: Heat = .nominal, memory: MemoryPressure = .normal, load: Double = 0) {
        self.heat = heat
        self.memory = memory
        self.load = load
    }

    public var strains: Set<Strain> {
        var strains: Set<Strain> = []
        if heat == .serious { strains.insert(.heat) }
        if memory == .short { strains.insert(.memory) }
        if memory == .critical { strains.insert(.memoryOut) }
        if load >= Self.tooMuch { strains.insert(.work) }
        return strains
    }

    /// No notice comes when the load changes, so it is worth another look soon while this is so.
    public var suggestWork: Bool { heat > .nominal || memory > .normal || load >= Self.busy }
}
