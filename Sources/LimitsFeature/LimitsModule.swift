import HubKit
import HubStyle
import Limits
import NotchShell

extension HubModule {
    /// How much of its allowance each coding agent has used.
    public static func limits(_ store: LimitsStore, changes: ModuleChanges) -> HubModule {
        HubModule(
            id: ID("limits"), name: "Limits", changes: changes, run: { await store.follow() }, glance: { Glance(store.lines) },
            section: ModuleSection(tiles: { store.hasSource || !store.lines.isEmpty ? [.limits(store)] : [] }) { _ in LimitsPage(store: store) }
        )
    }
}

extension ModuleTile {
    static func limits(_ store: LimitsStore) -> ModuleTile {
        ModuleTile(id: "limits", width: .half, tint: Tint(Palette.purple, Palette.pink), opensPage: true, label: { store.spoken }) { _ in
            LimitsTile(store: store)
        }
    }
}

extension Glance {
    /// Only for the one that is nearest to its limit, and only when it is near.
    init?(_ lines: [LimitLine]) {
        guard let first = lines.first, first.front.isNear else { return nil }
        let words = "\([first.owner.agent, first.owner.profile].compactMap(\.self).joined(separator: " ")) \(first.front.percent)%"
        self.init(
            urgency: .warning, symbol: "gauge.with.needle.fill", color: first.front.color, text: first.front.percent.formatted(),
            words: words, label: "\(first.owner.agent) has used \(first.front.percent) percent of its limit",
            note: Note(id: "\(first.owner.agent) \(first.owner.profile ?? "") \(first.front.percent / 10)", title: words, detail: "Limit") // near, and again when it is used up
        )
    }
}
