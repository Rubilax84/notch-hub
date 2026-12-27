import LoadCore

/// The temperature of the processor: of its hottest core, as heat slows the Mac down where it is worst.
struct HeatMeter: Instrument {
    /// A sensor of a core that sleeps, or one that is broken, tells less or more than this.
    static let plausible = 5.0...130

    private let place: Temperature.Place
    private let sensors: () -> [Double]

    /// The cores' own sensors, or the hottest of the chip's where they are not known. `nil` when there are none at all.
    init?(smc: SMC?) {
        if let smc, case let keys = Self.coreKeys(among: smc.keys()), !keys.isEmpty {
            self.init(place: .processor) { keys.compactMap(smc.number) }
        } else if let sensors = HeatSensors() {
            self.init(place: .hottestSensor, sensors: sensors.temperatures)
        } else {
            return nil
        }
    }

    init(place: Temperature.Place, sensors: @escaping () -> [Double]) {
        self.place = place
        self.sensors = sensors
    }

    func read(into sample: inout LoadSample, at time: Double) {
        guard let hottest = sensors().filter(Self.plausible.contains).max() else { return }
        sample.temperature = .known(Temperature(celsius: hottest, place: place))
    }

    /// `Tp` stands for the fast cores and `Te` for the efficient ones. Without the former, which are the hottest by far,
    /// the rest would tell of a cool processor that is not (an M3 is said to name them otherwise).
    static func coreKeys(among keys: [String]) -> [String] {
        let fast = keys.filter { $0.hasPrefix("Tp") }
        return fast.isEmpty ? [] : fast + keys.filter { $0.hasPrefix("Te") }
    }
}

/// How fast the fans turn.
struct FanMeter: Instrument {
    private let count: Int
    private let speed: (Int) -> Double?

    init?(smc: SMC) { self.init(count: smc.number("FNum").map { Int($0) } ?? 0) { smc.number("F\($0)Ac") } }

    /// `nil` for a Mac without one.
    init?(count: Int, speed: @escaping (Int) -> Double?) {
        guard count > 0 else { return nil }
        self.count = count
        self.speed = speed
    }

    func read(into sample: inout LoadSample, at time: Double) {
        let speeds = (0..<count).compactMap(speed).filter { (0...20_000).contains($0) }
        if speeds.count == count { sample.fans = .known(speeds) }
    }
}

/// What the whole Mac takes, with its display.
struct MacPowerMeter: Instrument {
    private let watts: () -> Double?

    /// `nil` for a Mac that does not tell.
    init?(smc: SMC) { self.init { smc.number("PSTR") } }

    init?(watts: @escaping () -> Double?) {
        guard watts() != nil else { return nil }
        self.watts = watts
    }

    func read(into sample: inout LoadSample, at time: Double) {
        if let watts = watts(), (0...1000).contains(watts) { sample.macPower = .known(watts) }
    }
}
