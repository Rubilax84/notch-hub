import Foundation

/// `2026/12/27`, so many days ago: the folder in which Codex keeps the sessions of that day.
public func dayFolder(_ daysAgo: Int) -> String {
    Date.now.addingTimeInterval(-86_400 * Double(daysAgo)).formatted(Date.VerbatimFormatStyle(
        format: "\(year: .defaultDigits)/\(month: .twoDigits)/\(day: .twoDigits)", timeZone: .current, calendar: Calendar(identifier: .gregorian)
    ))
}
