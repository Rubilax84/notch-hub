import Foundation

extension Date {
    private static let day: TimeInterval = 24 * 60 * 60

    /// A moment to come as the voice says it: "at 5 PM" for the next day, "on Monday" for those after. `nil` where neither would tell which.
    /// Always with AM and PM and without a colon, for so it is said in English.
    public func spokenAhead(of now: Date, timeZone: TimeZone = .current) -> String? {
        let ahead = timeIntervalSince(now)
        guard ahead > 0, ahead < 6 * Self.day else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        (calendar.timeZone, calendar.locale) = (timeZone, Locale(identifier: "en_US"))
        let parts = calendar.dateComponents([.hour, .minute, .weekday], from: self), hour = parts.hour ?? 0, minute = parts.minute ?? 0
        if ahead >= Self.day { return "on \(calendar.weekdaySymbols[(parts.weekday ?? 1) - 1])" }
        let minutes = minute == 0 ? "" : minute < 10 ? " oh \(minute)" : " \(minute)"
        return "at \(hour % 12 == 0 ? 12 : hour % 12)\(minutes) \(hour < 12 ? "AM" : "PM")"
    }
}
