import Foundation

extension Date {
    /// How long something has gone on that began then, in its largest whole unit: "4 min". `nil` for less than a minute.
    public func lasted(until now: Date, locale: Locale = .current) -> String? {
        let elapsed = now.timeIntervalSince(self)
        guard elapsed >= 60 else { return nil }
        return Duration.seconds(elapsed).formatted(
            .units(allowed: [.days, .hours, .minutes], width: .abbreviated, maximumUnitCount: 1, fractionalPart: .hide(rounded: .down)).locale(locale)
        )
    }
}
