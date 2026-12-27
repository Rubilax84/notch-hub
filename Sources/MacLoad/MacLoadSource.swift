import LoadCore

/// Reads this Mac. Everything it opens is closed again when nobody listens any more.
public struct MacLoadSource: LoadSource {
    /// Most figures are changes between two samples: the second one comes sooner, so that they are there at once.
    static let firstPause = Duration.milliseconds(300)

    private let instruments: @Sendable () -> [any Instrument]
    private let pause: Duration
    private let priority: TaskPriority

    public init() { self.init(instruments: Self.ofThisMac) }

    init(pause: Duration = .seconds(2), priority: TaskPriority = .utility, instruments: @escaping @Sendable () -> [any Instrument]) {
        self.pause = pause
        self.priority = priority
        self.instruments = instruments
    }

    public func samples() -> AsyncStream<LoadSample> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let work = Task.detached(priority: priority) {
                var instruments = instruments()
                var pause = min(Self.firstPause, pause)
                while !Task.isCancelled {
                    continuation.yield(instruments.sample(at: awakeTime()))
                    try? await Task.sleep(for: pause, tolerance: pause / 10)
                    pause = self.pause
                }
            }
            continuation.onTermination = { _ in work.cancel() }
        }
    }

    @Sendable static func ofThisMac() -> [any Instrument] {
        let smc = SMC()
        let parts: [(any Instrument)?] = [
            CoreMeter(), MemoryMeter(), ChipMeter(), HeatMeter(smc: smc), smc.flatMap(FanMeter.init), smc.flatMap(MacPowerMeter.init), JobMeter(),
        ]
        return parts.compactMap { $0 }
    }
}

extension [any Instrument] {
    mutating func sample(at time: Double) -> LoadSample {
        var sample = LoadSample()
        for index in indices { self[index].read(into: &sample, at: time) }
        return sample
    }
}
