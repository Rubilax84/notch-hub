import HubKit
import HubStyle
import Limits
import NotchShell
import SpokenWords

extension HubModule {
    /// How much of its allowance each coding agent has used.
    public static func limits(_ store: LimitsStore, changes: ModuleChanges) -> HubModule {
        HubModule(
            id: ID("limits"), name: "Limits", changes: changes, run: { await store.follow() },
            glance: { store.warning.map(Glance.init) }, happenings: { store.unseen.map { Happening($0, spoken: $0.spoken(in: store)) } },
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
        let owner = warning.owner, percent = warning.window.percent, name = [owner.agent, owner.profile].compactMap(\.self).joined(separator: " ")
        self.init(
            urgency: .warning, symbol: "gauge.with.needle.fill", color: warning.window.color, text: percent.formatted(),
            words: "\(name) \(percent)%", label: "\(owner.agent) has used \(percent) percent of its limit",
            note: Note(id: "\(name) \(percent / 10)", title: name, state: "\(percent)% used", color: warning.window.color) // near, and again when it is used up
        )
    }
}

extension Happening {
    /// Near, and again when it is used up.
    init(_ warning: LimitWarning, spoken: Spoken? = nil) {
        let owner = warning.owner, window = warning.window, isUsedUp = window.percent == 100
        let limit = [owner.agent, owner.profile, "\(window.minutes)", window.models].map { $0 ?? "" }.joined(separator: " ")
        self.init("\(limit) \(isUsedUp ? "used up" : "near")", isUsedUp ? .failure : .warning, isUsedUp ? Palette.red : Palette.yellow, spoken: spoken)
    }
}
