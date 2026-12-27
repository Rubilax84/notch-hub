import HubKit
import Limits
import NotchShell

extension HubModule {
    /// How much of its allowance each coding agent has used.
    public static func limits(_ store: LimitsStore, changes: ModuleChanges) -> HubModule {
        HubModule(
            id: ID("limits"), name: "Limits", changes: changes, run: { await store.follow() }, glance: { Glance(store.lines) },
            section: ModuleSection(isEmpty: { !store.hasSource && store.lines.isEmpty }) { _ in LimitListView(store: store) }
        )
    }
}

extension Glance {
    /// Only for the one that is nearest to its limit, and only when it is near.
    init?(_ lines: [LimitLine]) {
        guard let first = lines.first, first.front.isNear else { return nil }
        self.init(
            urgency: .warning, symbol: "gauge.with.needle.fill", color: first.front.color, text: first.front.percent.formatted(),
            label: "\(first.owner.agent) has used \(first.front.percent) percent of its limit"
        )
    }
}
