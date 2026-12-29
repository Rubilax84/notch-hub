/// Whether the Mac is kept awake, and why or why not.
public enum AwakeState: Equatable, Sendable {
    public enum Cause: Sendable { case always, work }

    public enum Obstacle: Sendable {
        case nothingWorks
        /// Nobody can tell whether something works.
        case untold
        case lowBattery
        /// macOS did not take the request.
        case refused
    }

    case held(Cause)
    /// It sleeps as ever. Without an obstacle nobody wants it otherwise, or it is not known yet what the Mac runs on.
    case free(Obstacle?)

    public var isHeld: Bool { if case .held = self { true } else { false } }
}

/// Decides from what is known. It holds no timer: `end` tells when to ask again.
struct AwakeRule {
    typealias Instant = ContinuousClock.Instant

    /// After the last work, so that it does not come and go between two turns.
    static let linger = Duration.seconds(60)
    /// Below the one it lets go, above the other it takes hold again. Between them it stays as it was.
    static let lowCharge = 20, enoughCharge = 25

    private var knowsPower = false
    private var isBatteryLow = false
    private var isAtWork: Bool?
    /// When the work that is over does not count any more.
    private(set) var end: Instant?

    mutating func take(_ power: PowerState) {
        knowsPower = true
        guard !power.isOnMains, let charge = power.charge else { return isBatteryLow = false }
        if charge < Self.lowCharge { isBatteryLow = true }
        if charge > Self.enoughCharge { isBatteryLow = false }
    }

    mutating func take(work: Bool?, at now: Instant) {
        if work != false { end = nil } else if isAtWork == true { end = now + Self.linger }
        isAtWork = work
    }

    func state(for choice: AwakeChoice, at now: Instant) -> AwakeState {
        guard choice != .off, knowsPower else { return .free(nil) }
        if isBatteryLow { return .free(.lowBattery) }
        if choice == .always { return .held(.always) }
        guard let isAtWork else { return .free(.untold) }
        return isAtWork || end.map { now < $0 } == true ? .held(.work) : .free(.nothingWorks)
    }
}
