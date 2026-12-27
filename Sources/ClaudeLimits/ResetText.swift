import Foundation

/// `Dec 27 at 8:40pm (UTC)`, also `Dec 27, 8:40pm (UTC)`, with the year where it is another one: `Jan 2, 2027 at 1pm (UTC)`.
struct ResetText {
    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    /// How far it may lie behind or past its window and still be believed.
    private static let slack: TimeInterval = 24 * 60 * 60

    let date: Date

    /// `nil` when it is written in another way, in another zone, or for a moment that a window this long cannot have.
    init?(_ text: some StringProtocol, minutes: Int, now: Date) {
        let form = #/([A-Z][a-z]{2}) ([0-9]{1,2})(?:, ([0-9]{4}))?(?: at |, )([0-9]{1,2})(?::([0-9]{2}))?(am|pm) \(UTC\)/#
        guard let parts = String(text).wholeMatch(of: form)?.output,
              let month = Self.months.firstIndex(of: String(parts.1)), let day = Int(parts.2),
              let hour = Int(parts.4), (1...12).contains(hour), let minute = Int(parts.5 ?? "00"), minute < 60 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let this = calendar.component(.year, from: now)
        let believed = now.addingTimeInterval(-Self.slack)...now.addingTimeInterval(TimeInterval(minutes) * 60 + Self.slack)
        // The year that is not said is the one that brings the reset near.
        let years = parts.3.flatMap { Int($0) }.map { $0...$0 } ?? (this - 1)...(this + 1)
        let found = years.lazy.compactMap { year -> Date? in
            let whole = DateComponents(calendar: calendar, year: year, month: month + 1, day: day, hour: hour % 12 + (parts.6 == "pm" ? 12 : 0), minute: minute)
            return whole.isValidDate ? whole.date : nil
        }.first { believed.contains($0) }
        guard let found else { return nil }
        date = found
    }
}
