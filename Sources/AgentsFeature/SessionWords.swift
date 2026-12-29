import Core
import Foundation
import VisibleText

extension Session {
    /// The folder it works in, by its name and in full. On a disk any character may be in them.
    var project: String { folder.lastPathComponent.visibleInLine }
    var path: String { folder.path(percentEncoded: false).visibleInLine }
}

extension SessionRow {
    var project: String { session.project }
    /// The project, and whose session it is where that is a question.
    var place: String { [project, whose].compactMap(\.self).joined(separator: " · ") }

    /// Where there is room for one word: how long it works, or what has become of it.
    func state(at now: Date, locale: Locale = .current) -> String {
        switch status {
        case .waiting, .working, .idle: time(at: now, locale: locale)
        case .finished: "Done"
        case .background: "In background"
        case .unknown: status.title
        }
    }

    /// How long it has been going on, or how long ago it stopped.
    func time(at now: Date, locale: Locale = .current) -> String {
        let elapsed = now.timeIntervalSince(session.since)
        if elapsed < 60 { return "Just now" }
        switch status {
        case .waiting, .working, .background:
            return Duration.seconds(elapsed).formatted(
                .units(allowed: [.days, .hours, .minutes], width: .abbreviated, maximumUnitCount: 1, fractionalPart: .hide(rounded: .down)).locale(locale)
            )
        case .finished, .idle, .unknown:
            return Date.AnchoredRelativeFormatStyle(anchor: session.since, presentation: .numeric, unitsStyle: .abbreviated, locale: locale).format(now)
        }
    }
}
