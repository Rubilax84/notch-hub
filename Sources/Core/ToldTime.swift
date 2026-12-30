import Foundation

extension Date {
    /// Two clocks are never quite the same.
    private static let slack: TimeInterval = 60

    /// When something was, as a file or another computer tells it in seconds since 1970. What is still to come was not: as the latest of all it would
    /// stand before everything else. It counts as unknown, like no time at all.
    public init(told seconds: TimeInterval, now: Date = .now) {
        self.init(timeIntervalSince1970: seconds > 0 && seconds <= now.timeIntervalSince1970 + Self.slack ? seconds : 0)
    }
}
