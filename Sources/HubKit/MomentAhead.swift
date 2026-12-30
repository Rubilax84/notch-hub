import Foundation

extension Date {
    private static let day: TimeInterval = 24 * 60 * 60

    /// A moment to come, in as few words as tell it from others: the time for today and the night, the day of the week as well for the days after,
    /// and later only the date.
    public func ahead(of now: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        let style = FormatStyle(locale: locale, timeZone: timeZone), ahead = timeIntervalSince(now)
        if ahead >= 6 * Self.day { return formatted(style.month(.abbreviated).day()) }
        return formatted(ahead >= Self.day ? style.weekday(.abbreviated).hour().minute() : style.hour().minute())
    }
}
