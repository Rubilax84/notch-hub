import LoadCore
import Observation

/// What the tile and the page show. The Mac is measured only while somebody looks.
@MainActor @Observable
final class LoadStore {
    private(set) var sample: LoadSample?
    private(set) var lastMinute = LastMinute()
    /// How many points the last minute was given so far.
    private(set) var turn = 0
    @ObservationIgnored private let source: any LoadSource
    @ObservationIgnored private let now: () -> LastMinute.Instant
    /// The hub can be open on several displays at once.
    @ObservationIgnored private var viewers = 0
    @ObservationIgnored private var sampling: Task<Void, Never>?

    init(_ source: some LoadSource, now: @escaping () -> LastMinute.Instant = { .now }) {
        self.source = source
        self.now = now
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
        turn += 1
    }
}
