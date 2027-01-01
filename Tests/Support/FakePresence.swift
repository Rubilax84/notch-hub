import Presence
@testable import Reaching

/// Somebody at the Mac, or not, as a test says.
@MainActor
public final class FakePresence: PresenceSource {
    public var isLocked = false, idle = Duration.zero
    public private(set) var asked = 0
    public private(set) var onLock: (@MainActor @Sendable () -> Void)?

    public init() {}

    public func absence() -> Absence {
        asked += 1
        return Absence(isLocked: isLocked, idle: idle)
    }

    public func start(onLock: @escaping @MainActor @Sendable () -> Void) { self.onLock = onLock }
    public func stop() { onLock = nil }

    public func lock() {
        isLocked = true
        onLock?()
    }
}

extension Reacher.Time {
    /// The time of the test, as a clock that stands still while the Mac sleeps.
    @MainActor public init(_ clock: TestClock, hold: @escaping () -> () -> Void = { {} }) {
        let begin = SuspendingClock.now, origin = clock.now
        self.init(now: { begin + (clock.now - origin) }, sleep: { try? await clock.sleep(until: origin + ($0 - begin), tolerance: nil) }, hold: hold)
    }
}
