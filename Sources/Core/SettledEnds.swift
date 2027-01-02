/// Passes on what a source tells, and the end of a turn a moment later (`FreshEnds`). It is for whoever shows sessions: a request is not to wait for it.
public struct SettledEnds<Base: SessionSource, C: Clock>: SessionSource where C.Duration == Duration {
    private let base: Base
    private let clock: C

    public init(_ base: Base, clock: C = ContinuousClock()) { (self.base, self.clock) = (base, clock) }

    public var source: AgentSource { base.source }

    public func reports() -> AsyncStream<SourceReport> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let teller = EndTeller(clock: clock) { continuation.yield($0) }
            let task = Task { [base] in
                for await report in base.reports() { await teller.take(report) }
                await teller.finish()
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// Tells the last report again once an end in it is no longer fresh. No timer runs while there is none.
private actor EndTeller<C: Clock> where C.Duration == Duration {
    private let clock: C
    private let say: @Sendable (SourceReport) -> Void
    private var ends = FreshEnds<C.Instant>()
    private var latest = SourceReport.nothing
    private var waiting: Task<Void, Never>?

    init(clock: C, say: @escaping @Sendable (SourceReport) -> Void) { (self.clock, self.say) = (clock, say) }

    func take(_ report: SourceReport) {
        latest = report
        tell()
    }

    private func tell() {
        let (sessions, next) = ends.follow(latest.sessions, at: clock.now)
        say(latest.showing(sessions))
        waiting?.cancel()
        waiting = next.map { moment in
            Task {
                try? await clock.sleep(until: moment, tolerance: nil)
                if !Task.isCancelled { tell() } // another list has come, and asks anew
            }
        }
    }

    /// The source has said its last: the ends in it are still told.
    func finish() async {
        while let waiting, !Task.isCancelled { await waiting.value }
    }
}
