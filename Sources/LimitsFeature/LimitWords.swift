import Foundation
import HubStyle
import Limits
import SwiftUI

extension LimitWindow {
    /// Of the figure that tells it: white while there is enough.
    var color: Color { percent == 100 ? Palette.rose : isNear ? Palette.yellow : .white }

    /// The same for its ring, `nil` while the ring has the colours of its agent.
    var warning: [Color]? { percent == 100 ? [Palette.red] : isNear ? [Palette.yellow] : nil }

    var share: Double { Double(percent) / 100 }

    /// How long it holds, "5 hours" or, for the one everybody calls so, "Week", and which models share it where not all do.
    func name(locale: Locale = .current) -> String {
        let units: Set<Duration.UnitsFormatStyle.Unit> = isLong ? [.days] : [.hours, .minutes]
        let length = minutes == Self.week ? "Week"
            : Duration.seconds(minutes * 60).formatted(.units(allowed: units, width: .wide, maximumUnitCount: 1).locale(locale))
        return length + (models.map { " of \($0)" } ?? "")
    }
}

extension LimitOwner {
    /// Where there is room for one word: the login, for that is what tells two of one agent apart.
    var shortName: String { profile ?? agent }
}

/// Somebody whose limits are asked for: with figures, or without where they gave none.
struct LimitEntry: Identifiable {
    static let unknown = "No figures"

    let owner: LimitOwner
    let words: LimitWords?
    var id: LimitOwner { owner }
    var spoken: String { words?.spoken ?? ([owner.agent, owner.profile].compactMap(\.self) + [Self.unknown]).joined(separator: ", ") }
}

extension LimitsStore {
    /// Those with figures first.
    func entries(at now: Date) -> [LimitEntry] {
        lines.map { LimitEntry(owner: $0.owner, words: LimitWords(line: $0, now: now)) } + mute.map { LimitEntry(owner: $0, words: nil) }
    }

    /// What stands in place of figures that are not there.
    var silence: String { phase == .answered ? "The agents gave no figures" : "Asking the agents…" }

    /// The tile in words, for VoiceOver.
    var spoken: String {
        (["Limits"] + (lines.isEmpty ? [silence] : entries(at: .now).prefix(LimitsTile.room).map(\.spoken))).joined(separator: ". ")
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

    /// Said once where the figures stand: a percentage alone may as well be what is left.
    static let unit = "used"

    /// What stands above the figures of an owner: how old they are and, over the first of them all, what they are of.
    func heading(isFirst: Bool) -> String? {
        let parts = [age, isFirst ? Self.unit : nil].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// How old the figure is, once it matters.
    var age: String? {
        guard let asOf = line.asOf else { return "age unknown" }
        guard now.timeIntervalSince(asOf) > Self.aged else { return nil }
        return Date.AnchoredRelativeFormatStyle(anchor: asOf, presentation: .numeric, unitsStyle: .abbreviated, locale: locale).format(now)
    }

    /// When the window in front starts anew.
    var reset: String? { reset(of: line.front) }
    func reset(of window: LimitWindow) -> String? { window.resets.map { "Resets \($0.ahead(of: now, locale: locale, timeZone: timeZone))" } }

    /// The rings, for VoiceOver.
    var spoken: String { joined([line.short, line.long].compactMap(\.self).map(said) + [reset].compactMap(\.self)) }
    /// Every window with its own reset.
    func spoken(_ windows: [LimitWindow]) -> String {
        joined(windows.map { [said($0), reset(of: $0)].compactMap(\.self).joined(separator: ", ") })
    }

    private func said(_ window: LimitWindow) -> String { "\(window.name(locale: locale)): \(window.percent) percent used" }
    private func joined(_ parts: [String]) -> String {
        ([line.owner.agent] + [line.owner.profile].compactMap(\.self) + parts + [age].compactMap(\.self)).joined(separator: ", ")
    }
}
