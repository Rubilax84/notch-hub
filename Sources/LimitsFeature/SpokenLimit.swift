import Foundation
import HubKit
import Limits
import SpokenWords

extension Spoken.Topic {
    public static let limits = Spoken.Topic(rawValue: "limits")
}

extension LimitWarning {
    /// With the figure of the moment in which it is said.
    @MainActor
    func spoken(in store: LimitsStore) -> Spoken {
        Spoken(.limits) {
            let latest = store.unseen.first { $0.owner == owner && $0.window.minutes == window.minutes && $0.window.models == window.models }
            return (latest ?? self).phrase(isOneOfSeveral: store.hasSeveral(of: owner.agent), at: .now)
        }
    }

    func phrase(isOneOfSeveral: Bool, at now: Date, timeZone: TimeZone = .current) -> SpokenPhrase {
        let login = isOneOfSeveral ? owner.profile.flatMap { SpokenName($0) }?.words : nil, models = window.models.flatMap { SpokenName($0) }?.words
        let whole = [window.spokenLength, "limit"].compactMap(\.self).joined(separator: " ")
        let bare = window.models == nil ? "its \(whole)" : "a \(whole)"
        let more = window.resets?.spokenAhead(of: now, timeZone: timeZone).map { " It starts over \($0)." } ?? ""
        func says(_ who: String, _ limit: String) -> String {
            window.percent == 100 ? "\(who) has used up \(limit).\(more)" : "\(who) has used \(window.percent) percent of \(limit).\(more)"
        }
        return SpokenPhrase(
            named: says(login.map { "\(owner.agent)'s \($0) login" } ?? owner.agent, models.map { "its \(whole) for \($0)" } ?? bare), bare: says(owner.agent, bare)
        )
    }
}

private extension LimitWindow {
    /// How long it holds, where that is a whole number of a unit that is said.
    var spokenLength: String? {
        if minutes == Self.week { return "weekly" }
        if minutes.isMultiple(of: 24 * 60) { return "\(minutes / (24 * 60))-day" }
        return minutes.isMultiple(of: 60) ? "\(minutes / 60)-hour" : nil
    }
}
