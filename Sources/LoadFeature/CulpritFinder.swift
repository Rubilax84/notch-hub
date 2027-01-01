import LoadCore

/// Finds out who loads the Mac when somebody is to be told of it while the hub is closed, and nothing is measured. It measures once and for a moment.
@MainActor
final class CulpritFinder {
    /// Who was to blame before that may not be now.
    static let holds = Duration.seconds(10)
    /// The second sample tells who keeps the processor busy.
    private static let most = 3

    private let source: any LoadSource
    private let now: () -> ContinuousClock.Instant
    private var found: (sample: LoadSample, at: ContinuousClock.Instant)?
    private var looking: Task<Void, Never>?

    init(_ source: some LoadSource, now: @escaping () -> ContinuousClock.Instant = { .now }) { (self.source, self.now) = (source, now) }

    /// What is known by now.
    var sample: LoadSample? { found.flatMap { now() - $0.at < Self.holds ? $0.sample : nil } }

    func look() {
        guard looking == nil else { return }
        looking = Task { [source] in
            var count = 0
            for await sample in source.samples() {
                found = (sample, now())
                count += 1
                if sample.jobs.value != nil || count == Self.most { break }
            }
            looking = nil
        }
    }
}
