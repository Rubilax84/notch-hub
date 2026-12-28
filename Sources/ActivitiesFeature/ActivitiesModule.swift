import Activities
import HubKit
import HubStyle
import NotchShell

extension HubModule {
    /// What other programs show: a tile for each activity, and a question for each program that comes for the first time.
    public static func activities(_ store: ActivityStore, changes: ModuleChanges) -> HubModule {
        HubModule(
            id: ID("programs"), name: "Programs", changes: changes,
            run: { await store.follow() },
            glance: { store.glance },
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
        let progress = entries.lazy.map(Glance.init).compactMap(\.progress).first // also of one that goes on while another has failed
        if let entry = entries.first(where: { !($0.isSeen && [.failed, .finished].contains($0.activity.state)) }) {
            var glance = Glance(entry)
            glance.progress = glance.progress ?? progress
            return glance
        }
        return newcomers.first { !seenNewcomers.contains($0.id) }.map {
            Glance(urgency: .news, symbol: "plus.app", color: Palette.blue, words: "New program", label: "\($0.client.name) wants to show something")
        }
    }
}

extension Glance {
    init(_ entry: ActivityBoard.Entry) {
        let activity = entry.activity, look = ActivityLook(activity), percent = activity.percent.map { "\($0)%" }
        self.init(
            urgency: look.urgency, symbol: look.symbol, color: look.color,
            text: percent.flatMap { $0.count <= 3 ? $0 : nil }, // of a whole there is nothing left to tell
            words: [String(activity.title.prefix(18)), percent].compactMap(\.self).joined(separator: " "),
            label: [entry.client.name, activity.title, look.words, percent].compactMap(\.self).joined(separator: ", "),
            note: activity.state == .working ? nil : Note(id: "\(entry.id.client)/\(entry.id.activity)/\(entry.change)", title: activity.title, detail: entry.client.name, stays: activity.state == .waiting),
            progress: activity.percent == nil ? nil : activity.progress.map { Progress($0, look.color) }
        )
    }
}

extension Activity {
    var percent: Int? { state == .working || state == .waiting ? progress.map { Int(($0 * 100).rounded(.down)) } : nil }
}
