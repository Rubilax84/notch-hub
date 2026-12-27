import Foundation
import Limits
import SwiftUI

extension LimitWindow {
    var symbol: String {
        switch percent {
        case ..<25: "gauge.with.dots.needle.0percent"
        case ..<50: "gauge.with.dots.needle.33percent"
        case ..<75: "gauge.with.dots.needle.67percent"
        default: "gauge.with.dots.needle.100percent"
        }
    }

    /// Quiet until it is near.
    var color: Color { percent == 100 ? .red : isNear ? .yellow : .secondary }

    /// How long it holds: "5h", "7d" or, for the one everybody calls so, "Week".
    func name(_ width: Duration.UnitsFormatStyle.UnitWidth, locale: Locale = .current) -> String {
        if minutes == Self.week { return "Week" }
        let units: Set<Duration.UnitsFormatStyle.Unit> = isLong ? [.days] : [.hours, .minutes]
        return Duration.seconds(minutes * 60).formatted(.units(allowed: units, width: width, maximumUnitCount: 1).locale(locale))
    }
}

/// A line in words. The moments are told as such, not as "in two hours": so they stay true without being drawn again.
struct LimitWords {
    let line: LimitLine
    let now: Date
    var locale = Locale.current
    var timeZone = TimeZone.current

    /// Older than this, a figure tells its age.
    private static let aged: TimeInterval = 5 * 60
    private static let day: TimeInterval = 24 * 60 * 60

    /// How old the figure is, once it matters.
    var age: String? {
        guard let asOf = line.asOf else { return "age unknown" }
        guard now.timeIntervalSince(asOf) > Self.aged else { return nil }
        return Date.AnchoredRelativeFormatStyle(anchor: asOf, presentation: .numeric, unitsStyle: .abbreviated, locale: locale).format(now)
    }

    /// When the window in front starts anew.
    var reset: String? { line.front.resets.map { "Resets \($0.formatted(style(for: $0.timeIntervalSince(now))))" } }

    /// The time for today and the night, the day of the week as well for the days after, and later only the date.
    private func style(for ahead: TimeInterval) -> Date.FormatStyle {
        let style = Date.FormatStyle(locale: locale, timeZone: timeZone)
        if ahead >= 6 * Self.day { return style.month(.abbreviated).day() }
        return ahead >= Self.day ? style.weekday(.abbreviated).hour().minute() : style.hour().minute()
    }

    /// All of it, for VoiceOver.
    var spoken: String {
        let windows = [line.short, line.long].compactMap(\.self).map { window in
            "\(window.name(.wide, locale: locale))\(window.models.map { " of \($0)" } ?? ""): \(window.percent) percent used"
        }
        return ([line.owner.agent] + [line.owner.profile].compactMap(\.self) + windows + [reset, age].compactMap(\.self)).joined(separator: ", ")
    }
}
