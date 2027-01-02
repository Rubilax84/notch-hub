import HubKit
import HubStyle
import NotchShell
import Quarantine
import SwiftUI
import VisibleText

extension HubModule {
    /// What envai has moved away, with a card for each when it happens, and the agent it holds back. `copy` puts a text on the clipboard.
    public static func quarantine(_ store: QuarantineStore, starts: StartStore, changes: ModuleChanges, copy: @escaping (String) -> Void) -> HubModule {
        HubModule(
            id: ID("envai"), name: "envai", changes: changes, run: { await follow(store, starts) },
            glance: { Glance(starts) ?? Glance(store) }, happenings: { [Happening(starts)].compactMap(\.self) + store.happenings },
            section: ModuleSection(
                tiles: { ModuleTile.quarantine(store).map { [$0] } ?? [] }, seen: { store.closed() },
                closed: ClosedTiles(areThere: { store.isPutAway }, show: { store.takeBack() })
            ) { _ in
                QuarantinePage(store: store, copy: copy)
            },
            // Somebody waits for the one, nobody for the other.
            attention: ModuleAttention(current: { Attention(starts.start) ?? Attention(store.card) }) { _ in
                EnvaiCard(starts: starts, store: store, copy: copy)
            },
            lack: { store.isKeeperMissing ? "envai is not on this Mac." : nil }
        )
    }

    private static func follow(_ store: QuarantineStore, _ starts: StartStore) async {
        async let quarantine: Void = store.follow()
        async let waiting: Void = starts.follow()
        _ = await (quarantine, waiting)
    }
}

private struct EnvaiCard: View {
    let starts: StartStore
    let store: QuarantineStore
    let copy: (String) -> Void

    var body: some View {
        if starts.start != nil { StartCard(store: starts) } else { QuarantineCard(store: store, copy: copy) }
    }
}

extension Glance {
    /// As long as an agent waits.
    @MainActor
    init?(_ store: StartStore) {
        guard let start = store.start else { return nil }
        self.init(
            urgency: .waiting, symbol: QuarantineWords.symbol, color: Palette.orange, text: "1", words: "Trust it?", label: "An agent waits for you to let it start",
            note: Note(id: start.id.uuidString, title: "Start of \(start.agent)", state: "Waiting", color: Palette.orange, stays: true)
        )
    }

    /// Until the user has looked. It says how many, and nothing of what they are called.
    @MainActor
    init?(_ store: QuarantineStore) {
        let count = store.news.count
        guard count > 0 || store.hasWord else { return nil }
        let words = count > 0 ? "\(min(count, 99)) in quarantine" : "Danger found"
        self.init(
            urgency: .warning, symbol: QuarantineWords.symbol, color: Palette.yellow, text: count > 0 ? min(count, 99).formatted() : nil, words: words,
            label: count > 0 ? "envai moved \(QuarantineWords.things(count)) to quarantine" : "envai found something dangerous",
            note: Note(id: words, title: count > 0 ? "envai quarantine" : "Found by envai", state: count > 0 ? "New" : "Danger", color: Palette.yellow)
        )
    }
}

extension Happening {
    @MainActor
    init?(_ store: StartStore) {
        guard let start = store.start else { return nil }
        self.init("start \(start.id)", .waiting, Palette.orange, spoken: start.spoken, phone: start.phone)
    }
}

private extension QuarantineStore {
    var happenings: [Happening] { news.sorted().map { Happening("moved \($0)", .warning, Palette.yellow, spoken: .moved) } + (hasWord ? [Happening("danger", .warning, Palette.yellow, spoken: .danger)] : []) }
}

extension Attention {
    init?(_ start: StoppedStart?) {
        guard let start else { return nil }
        self.init(id: start.id, title: "Trust This?", announcement: "An agent waits for you to let it start", spoken: start.spoken, phone: start.phone)
    }

    init?(_ card: QuarantineCards.Card?) {
        guard let card else { return nil }
        self.init(id: card.id, title: "Quarantine", announcement: "envai moved something to quarantine", spoken: .moved)
    }
}

enum QuarantineWords {
    static let symbol = "shield.lefthalf.filled"

    /// The id is envai's own, and yet nothing in it may hide.
    static func forgetting(_ thing: QuarantinedThing) -> String { "envai watch forget \(thing.id.visibleInLine)" }
    static func things(_ count: Int) -> String { count == 1 ? "1 thing" : "\(count) things" }
    static func files(_ count: Int) -> String { count == 1 ? "1 file" : "\(count) files" }
}
