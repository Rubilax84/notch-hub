import LoadCore
import Observation

/// What the tile and the page show. The Mac is measured only while somebody looks; how busy the processor is, is known all the
/// time, so that the last minute is there at once.
@MainActor @Observable
final class LoadStore {
    private(set) var sample: LoadSample?
    private(set) var lastMinute = LastMinute()
    @ObservationIgnored private let source: any LoadSource
    @ObservationIgnored private let uses: any UseSource
    @ObservationIgnored private let now: () -> LastMinute.Instant
    /// The hub can be open on several displays at once.
    @ObservationIgnored private var viewers = 0
    @ObservationIgnored private var sampling: Task<Void, Never>?

    init(_ source: some LoadSource, uses: some UseSource, now: @escaping () -> LastMinute.Instant = { .now }) {
        self.source = source
        self.uses = uses
        self.now = now
    }

    /// Until it is cancelled. While somebody looks the measured figures count, so that all on the page changes at one moment.
    func follow() async {
        for await use in uses.uses() where viewers == 0 || lastMinute.isLate(at: now()) { lastMinute.add(use, at: now()) }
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
        sample = sample?.awaited // by the next time it is not true any more
    }

    private func take(_ sample: LoadSample) {
        guard viewers > 0 else { return }
        self.sample = sample
        guard let use = sample.processor.value else { return }
        lastMinute.add(use, at: now())
    }
}
