import Activities
import HubKit
import HubStyle
import NotchShell
import SwiftUI

extension HubModule {
    /// What other programs show: a tile for each activity, and a question for each program that comes for the first time.
    public static func activities(_ store: ActivityStore, changes: ModuleChanges) -> HubModule {
        HubModule(
            id: ID("programs"), name: "Programs", changes: changes,
            run: { await store.follow() },
            glance: { store.glance }, happenings: { store.happenings },
            section: ModuleSection(
                tiles: { store.newcomers.map { .newcomer($0, store) } + store.entries.map { .activity($0, store) } },
                seen: { store.seen() }
            )
        )
    }
}

extension ActivityStore {
    /// What is over counts until it has been seen; what waits or goes on, for as long as it does.
    var glance: Glance? {
        let progress = entries.lazy.compactMap { Glance($0).progress }.first // also of one that goes on while another has failed
        if let entry = told.first {
            var glance = Glance(entry, of: told.count { $0.activity.state == entry.activity.state })
            glance.progress = glance.progress ?? progress
            return glance
        }
        return strangers.first.map {
            Glance(
                urgency: .news, symbol: "plus.app", color: Palette.sky, text: strangers.count.formatted(), words: "New program", label: "\($0.client.name) wants to show something",
                note: .init(id: "new \($0.id)", title: $0.client.name, state: "New", color: Palette.sky)
            )
        }
    }

    var happenings: [Happening] { told.compactMap(Happening.init) + strangers.map { Happening("new \($0.id)", .news, Palette.blue, spoken: .newcomer) } }

    private var told: [ActivityBoard.Entry] { entries.filter { !($0.isSeen && [.failed, .finished].contains($0.activity.state)) } }
    private var strangers: [Newcomer] { newcomers.filter { !seenNewcomers.contains($0.id) } }
}

extension Happening {
    init?(_ entry: ActivityBoard.Entry) {
        let weight: Weight, color: Color
        switch entry.activity.state {
        case .waiting: (weight, color) = (.waiting, Palette.orange)
        case .failed: (weight, color) = (.failure, Palette.red)
        case .finished: (weight, color) = (.news, Palette.green)
        case .working: return nil
        }
        self.init("\(entry.activity.state) \(entry.id.client)/\(entry.id.activity)", time: .began(Double(entry.change)), weight, color, spoken: entry.spoken)
    }
}

extension Glance {
    /// `count`: how many stand as this one does.
    init(_ entry: ActivityBoard.Entry, of count: Int = 1) {
        let activity = entry.activity, look = ActivityLook(activity), percent = activity.percent.map { "\($0)%" }
        self.init(
            urgency: look.urgency, symbol: look.symbol, color: look.color,
            text: activity.state != .working ? count.formatted() : percent.flatMap { $0.count <= 3 ? $0 : nil }, // of a whole there is nothing left to tell
            words: activity.state == .working ? [activity.title, percent].compactMap(\.self).joined(separator: " ") : "\(count) \(look.word.lowercased())",
            label: [entry.client.name, activity.title, look.words, percent].compactMap(\.self).joined(separator: ", "),
            note: activity.state == .working ? nil : Note(id: "\(entry.id.client)/\(entry.id.activity)/\(entry.change)", title: activity.title, state: look.word, color: look.color, stays: activity.state == .waiting),
            progress: activity.percent == nil ? nil : activity.progress.map { Progress($0, look.color, id: "\(entry.id.client)/\(entry.id.activity)", title: activity.title) }
        )
    }
}

extension Activity {
    var percent: Int? { state == .working || state == .waiting ? progress.map { Int(($0 * 100).rounded(.down)) } : nil }
}
