import HubKit
import HubStyle
import NotchShell
import Quarantine

extension HubModule {
    /// What envai has moved away, with a card for each when it happens. `copy` puts a text on the clipboard.
    public static func quarantine(_ store: QuarantineStore, changes: ModuleChanges, copy: @escaping (String) -> Void) -> HubModule {
        HubModule(
            id: ID("envai"), name: "envai", changes: changes, run: { await store.follow() }, glance: { Glance(store) },
            section: ModuleSection(tiles: { ModuleTile.quarantine(store).map { [$0] } ?? [] }, seen: { store.closed() }) { _ in
                QuarantinePage(store: store, copy: copy)
            },
            attention: ModuleAttention(current: { Attention(store.card) }) { _ in QuarantineCard(store: store, copy: copy) }
        )
    }
}

extension Glance {
    /// Until the user has looked. It says how many, and nothing of what they are called.
    @MainActor
    init?(_ store: QuarantineStore) {
        let count = store.news.count
        guard count > 0 || store.hasWord else { return nil }
        self.init(
            urgency: .warning, symbol: QuarantineWords.symbol, color: Palette.yellow, text: count > 0 ? min(count, 99).formatted() : nil,
            label: count > 0 ? "envai moved \(QuarantineWords.things(count)) to quarantine" : "envai found something dangerous"
        )
    }
}

extension Attention {
    init?(_ card: QuarantineStore.Card?) {
        guard let card else { return nil }
        self.init(id: card.id, title: "Quarantine", announcement: "envai moved something to quarantine")
    }
}

enum QuarantineWords {
    static let symbol = "shield.lefthalf.filled"

    static func things(_ count: Int) -> String { count == 1 ? "1 thing" : "\(count) things" }
    static func files(_ count: Int) -> String { count == 1 ? "1 file" : "\(count) files" }
}
