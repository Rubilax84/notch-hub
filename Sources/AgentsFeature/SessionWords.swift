import Core
import Foundation
import HubKit
import NotchShell
import VisibleText

extension Session {
    /// The folder it works in, by its name and in full. On a disk any character may be in them.
    var project: String { folder.lastPathComponent.visibleInLine }
    var path: String { folder.path(percentEncoded: false).visibleInLine }
    /// Its own name, where it has one: one without is called after its folder by whoever reads it.
    var title: String? { name == project ? nil : name }
    /// Since when it does what it does. `nil` where nobody knows: that is told as the beginning of 1970, or as no time at all.
    var knownSince: Date? { since.timeIntervalSince1970 > 0 ? since : nil }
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

    /// How long it waits for the user already. `nil` in the first minute, and where nobody knows.
    func waited(until now: Date) -> String? { session.knownSince?.lasted(until: now) }

    /// How long it has been going on, or how long ago it stopped.
    func time(at now: Date, locale: Locale = .current) -> String {
        guard let lasted = session.since.lasted(until: now, locale: locale) else { return "Just now" }
        switch status {
        case .waiting, .working, .background:
            return lasted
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
        case .interrupted: "It was interrupted"
        case .other: nil
        }
    }
}
