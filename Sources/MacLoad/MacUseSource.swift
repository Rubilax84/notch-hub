import LoadCore

/// The processor alone, for as long as the hub runs.
public struct MacUseSource: UseSource {
    private let source: MacLoadSource

    /// Not at the low priority of the other figures: with every core busy it would come too late, and leave a gap at the very
    /// moment that is worth a look.
    public init() { self.init(source: MacLoadSource(priority: .userInitiated) { [CoreMeter(kinds: [])] }) }

    init(source: MacLoadSource) { self.source = source }

    public func uses() -> AsyncStream<Double> {
        let samples = source.samples()
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let work = Task {
                for await sample in samples { if let use = sample.processor.value { continuation.yield(use) } }
                continuation.finish()
            }
            continuation.onTermination = { _ in work.cancel() }
        }
    }
}
