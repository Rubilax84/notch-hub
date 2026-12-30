import Core
import Foundation
import HubKit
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
        case .background: "In background"
        case .asking, .stopped, .finished, .unknown: status.word
        }
    }

    /// Why it was stopped, where there is something to say of it.
    var reason: String? { finished?.cause?.words }

    /// Below its state on the page: the reason and the time. When it can go on is worth more than how long ago it stopped.
    func details(at now: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> [String] {
        if let limitEnds { return ["Limit resets \(limitEnds.ahead(of: now, locale: locale, timeZone: timeZone))"] }
        return [reason, time(at: now, locale: locale)].compactMap(\.self)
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
        case .asking, .stopped, .finished, .idle, .unknown:
            return Date.AnchoredRelativeFormatStyle(anchor: session.since, presentation: .numeric, unitsStyle: .abbreviated, locale: locale).format(now)
        }
    }
}

private extension StopCause {
    /// Words of our own: nothing of what the agent said of the error is ever here.
    var words: String? {
        switch self {
        case .tooManyRequests: "Limit reached"
        case .billing: "Billing"
        case .signIn: "Sign in again"
        case .other: nil
        }
    }
}
