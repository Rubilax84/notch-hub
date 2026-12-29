import HubKit
import HubStyle
import Limits
import NotchShell

extension HubModule {
    /// How much of its allowance each coding agent has used.
    public static func limits(_ store: LimitsStore, changes: ModuleChanges) -> HubModule {
        HubModule(
            id: ID("limits"), name: "Limits", changes: changes, run: { await store.follow() }, glance: { store.warning.map(Glance.init) },
            section: ModuleSection(tiles: { store.isShown ? [.limits(store)] : [] }, seen: { store.markSeen() }) { _ in LimitsPage(store: store) },
            opened: { store.request() }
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
    init(_ warning: LimitWarning) {
        let owner = warning.owner, percent = warning.window.percent
        let words = "\([owner.agent, owner.profile].compactMap(\.self).joined(separator: " ")) \(percent)%"
        self.init(
            urgency: .warning, symbol: "gauge.with.needle.fill", color: warning.window.color, text: percent.formatted(),
            words: words, label: "\(owner.agent) has used \(percent) percent of its limit",
            note: Note(id: "\(owner.agent) \(owner.profile ?? "") \(percent / 10)", title: words, detail: "Limit") // near, and again when it is used up
        )
    }
}
