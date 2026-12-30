import LoadCore
import Observation

/// What the tile and the page show. The Mac is measured only while somebody looks, and once at the start; what was measured last stands until the
/// next figures are there. How busy the processor is, is known all the time, so that the last minute is there at once.
@MainActor @Observable
final class LoadStore {
    private(set) var sample: LoadSample?
    private(set) var lastMinute = LastMinute()
    @ObservationIgnored private let source: any LoadSource
    @ObservationIgnored private let uses: any UseSource
    @ObservationIgnored private let now: () -> LastMinute.Instant
    @ObservationIgnored private let onUse: (Double) -> Void
    /// The hub can be open on several displays at once.
    @ObservationIgnored private var viewers = 0
    @ObservationIgnored private var sampling: Task<Void, Never>?

    /// `onUse` is told how busy the processor is, each time that is known.
    init(_ source: some LoadSource, uses: some UseSource, now: @escaping () -> LastMinute.Instant = { .now }, onUse: @escaping (Double) -> Void = { _ in }) {
        self.source = source
        self.uses = uses
        self.now = now
        self.onUse = onUse
    }

    /// Until it is cancelled. While somebody looks the measured figures count, so that all on the page changes at one moment.
    func follow() async {
        async let first: Void = measureOnce()
        for await use in uses.uses() where viewers == 0 || lastMinute.isLate(at: now()) {
            add(use)
            if viewers == 0 { sample?.processor = .known(use) }
        }
        await first
    }

    /// So that there are figures when somebody looks for the first time. Most are a change between two samples.
    private func measureOnce() async {
        var count = 0
        for await sample in source.samples() {
            guard viewers == 0 else { return }
            show(sample)
            count += 1
            if count == 2 { return }
        }
    }

    /// Measures until it is cancelled. All viewers share one measurement.
    func look() async {
        viewers += 1
        if viewers == 1 { sampling = Task { [weak self, source] in for await sample in source.samples() { self?.take(sample) } } }
        for await _ in AsyncStream(Never.self, { _ in }) {} // says nothing, and ends when we are cancelled
        viewers -= 1
        guard viewers == 0 else { return }
        sampling?.cancel()
        sampling = nil
    }

    private func take(_ sample: LoadSample) {
        guard viewers > 0 else { return }
        show(sample)
        guard let use = sample.processor.value else { return }
        add(use)
    }

    private func add(_ use: Double) {
        lastMinute.add(use, at: now())
        onUse(use)
    }

    private func show(_ latest: LoadSample) { sample = sample.map(latest.filled) ?? latest }
}
