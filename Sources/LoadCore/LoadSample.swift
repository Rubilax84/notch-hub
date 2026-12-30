import VisibleText

/// The Mac at one moment. What nobody has filled in is missing, and nothing else suffers from it.
public struct LoadSample: Equatable, Sendable {
    /// Of the chip.
    public var power = Figure<ChipPower>.missing
    /// Of the whole Mac with its display, in watts.
    public var macPower = Figure<Double>.missing
    /// How much of all cores is in use, 0 to 1.
    public var processor = Figure<Double>.missing
    /// The kinds of cores, the fastest first. Empty when they cannot be told apart.
    public var cores: [CoreKind] = []
    /// How much of the time graphics work, 0 to 1.
    public var graphics = Figure<Double>.missing
    public var temperature = Figure<Temperature>.missing
    public var memory = Figure<Memory>.missing
    /// Missing on a Mac without one.
    public var fans = Figure<[Fan]>.missing
    /// What keeps the processor busy, the heaviest first, `Job.limit` at most.
    public var jobs = Figure<[Job]>.missing
    /// The job with the most memory.
    public var memoryHolder = Figure<MemoryHolder>.missing

    public init() {}

    /// This sample, with what was told last for all that takes a second one to be told.
    public func filled(from last: LoadSample) -> LoadSample {
        var next = self
        next.power = power.filled(from: last.power)
        next.macPower = macPower.filled(from: last.macPower)
        next.processor = processor.filled(from: last.processor)
        next.cores = cores.map { kind in
            guard let before = last.cores.first(where: { $0.name == kind.name }) else { return kind }
            var kind = kind
            (kind.use, kind.frequency) = (kind.use.filled(from: before.use), kind.frequency.filled(from: before.frequency))
            return kind
        }
        next.graphics = graphics.filled(from: last.graphics)
        next.temperature = temperature.filled(from: last.temperature)
        next.memory = memory.filled(from: last.memory)
        next.fans = fans.filled(from: last.fans)
        next.jobs = jobs.filled(from: last.jobs)
        next.memoryHolder = memoryHolder.filled(from: last.memoryHolder)
        return next
    }
}

/// In watts. A part the chip does not tell is `nil`.
public struct Fan: Equatable, Sendable {
    /// In a minute.
    public var turns: Double
    /// The most it can.
    public var most: Double?

    public init(turns: Double, most: Double? = nil) {
        self.turns = turns
        self.most = most
    }
}

public struct ChipPower: Equatable, Sendable {
    public var processor: Double?
    public var graphics: Double?
    public var neuralEngine: Double?
    public var memory: Double?

    public init(processor: Double? = nil, graphics: Double? = nil, neuralEngine: Double? = nil, memory: Double? = nil) {
        self.processor = processor
        self.graphics = graphics
        self.neuralEngine = neuralEngine
        self.memory = memory
    }

    /// Processor, graphics and neural engine, as `powermetrics` and other tools add it up.
    /// Without the processor it would be a small number that looks like a quiet Mac, so there is none.
    public var total: Double? { processor.map { $0 + (graphics ?? 0) + (neuralEngine ?? 0) } }
}

public struct CoreKind: Equatable, Sendable, Identifiable {
    /// As macOS calls it, "Super" or "Efficiency".
    public var name: String
    public var count: Int
    /// 0 to 1.
    public var use = Figure<Double>.pending
    /// In hertz, over the time the cores were working.
    public var frequency = Figure<Double>.missing
    public var id: String { name }

    public init(name: String, count: Int) {
        self.name = name
        self.count = count
    }
}

public struct Temperature: Equatable, Sendable {
    public enum Place: Sendable {
        /// The hottest core.
        case processor
        /// The hottest sensor on the chip: which one stands for the cores is not known there.
        case hottestSensor
    }

    public var celsius: Double
    public var place: Place
    /// macOS holds the Mac back to cool it, at whatever temperature.
    public var slowsDown: Bool

    public init(celsius: Double, place: Place, slowsDown: Bool = false) {
        self.celsius = celsius
        self.place = place
        self.slowsDown = slowsDown
    }
}

/// In bytes, and how macOS copes.
public struct Memory: Equatable, Sendable {
    public var used: UInt64
    public var total: UInt64
    public var pressure: MemoryPressure

    public init(used: UInt64, total: UInt64, pressure: MemoryPressure = .normal) {
        self.used = used
        self.total = total
        self.pressure = pressure
    }
}

/// Who to ask for memory when it runs low.
public struct MemoryHolder: Equatable, Sendable {
    public let name: String
    /// The folder of the project it works in.
    public let project: String?
    public let bytes: UInt64

    /// A file or a folder can be called anything.
    public init(name: String, project: String? = nil, bytes: UInt64) {
        self.name = name.visibleInLine
        self.project = project?.visibleInLine
        self.bytes = bytes
    }
}

/// A process with all it started.
public struct Job: Equatable, Sendable, Identifiable {
    /// More would be a list to read, not a culprit.
    public static let limit = 3

    public struct ID: Hashable, Sendable {
        public let process: Int32
        public let start: UInt64

        /// Process ids are used again, so the start belongs to it.
        public init(process: Int32, start: UInt64) {
            self.process = process
            self.start = start
        }
    }

    public var id: ID
    public let name: String
    /// The folder of the project it works in.
    public let project: String?
    /// 1 is one core in full use.
    public var share: Double

    /// A file or a folder can be called anything.
    public init(id: ID, name: String, project: String? = nil, share: Double) {
        self.id = id
        self.name = name.visibleInLine
        self.project = project?.visibleInLine
        self.share = share
    }
}
