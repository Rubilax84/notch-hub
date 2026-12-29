import Foundation

/// The time by which a link is kept.
struct LinkClock: Sendable {
    let now: @Sendable () -> ContinuousClock.Instant
    /// What a clock on the wall says, to be held against that of a server.
    let date: @Sendable () -> Date
    /// Throws when it is called off.
    let sleep: @Sendable (_ until: ContinuousClock.Instant) async throws -> Void

    init<C: Clock>(_ clock: C, date: @escaping @Sendable () -> Date = { .now }) where C.Instant == ContinuousClock.Instant {
        now = { clock.now }
        self.date = date
        sleep = { try await clock.sleep(until: $0, tolerance: nil) }
    }

    /// Does something later. To be called off by cancelling it.
    func after(_ time: Duration, _ action: @escaping @Sendable () -> Void) -> Task<Void, Never> {
        let moment = now().advanced(by: time)
        return Task { [sleep] in
            guard (try? await sleep(moment)) != nil, !Task.isCancelled else { return }
            action()
        }
    }
}
