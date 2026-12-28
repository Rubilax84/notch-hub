import AgentLink
import HubKit
import HubStyle
import NotchShell
import Observation
import SwiftUI

extension HubModule {
    /// Offers to bring an agent's requests to the notch, for as long as none come and `isWanted`. `agent` is what it is called, `refuse` ends
    /// the offer for good.
    public static func link(_ store: LinkStore, agent: String, isWanted: @escaping @MainActor @Sendable () -> Bool, refuse: @escaping () -> Void) -> HubModule {
        let changes = ModuleChanges()
        let offer: @MainActor @Sendable () -> LinkOffer? = { LinkOffer(store, agent: agent, isWanted: isWanted()) }
        return HubModule(
            id: ID("link"), name: agent, changes: changes,
            run: {
                async let look: Void = store.look()
                async let telling: Void = follow(offer, store, changes)
                _ = await (look, telling)
            },
            glance: { store.isSeen ? nil : offer().flatMap(Glance.init) },
            section: ModuleSection(tiles: { offer().map { [.link($0, store)] } ?? [] }, seen: { store.closed(); changes.tell() }) { _ in
                if let offer = offer() { LinkPage(offer: offer, store: store, refuse: refuse) }
            }
        )
    }

    private static func follow(_ offer: @escaping @MainActor @Sendable () -> LinkOffer?, _ store: LinkStore, _ changes: ModuleChanges) async {
        for await _ in Observations({ offer() }) { changes.tell() }
    }
}

/// The offer as it stands, in words.
struct LinkOffer: Equatable, Sendable {
    enum State: Equatable { case open, working, failed, done }

    let agent: String
    let state: State

    /// `nil` when there is nothing to offer.
    @MainActor
    init?(_ store: LinkStore, agent: String, isWanted: Bool) {
        self.agent = agent
        if let login = store.offered {
            guard isWanted else { return nil }
            state = switch store.steps[login.id] {
            case nil: .open
            case .working: .working
            case .failed: .failed
            }
        } else {
            guard store.isFresh, isWanted else { return nil }
            state = .done
        }
    }

    var title: String {
        switch state {
        case .open, .failed: "Connect \(agent)"
        case .working: "Connecting \(agent)…"
        case .done: "\(agent) is connected"
        }
    }

    var detail: String {
        switch state {
        case .open, .working: "Allow or deny its requests right here"
        case .failed: "It did not work. Try again"
        case .done: "In sessions you start from now on"
        }
    }

    /// Whether a click can bring it about.
    var canAccept: Bool { state == .open || state == .failed }
}

extension Glance {
    /// Until the hub has been opened once: only then does the user know of it.
    init?(_ offer: LinkOffer) {
        guard offer.state == .open else { return nil }
        self.init(urgency: .news, symbol: LinkLook.symbol, color: Palette.blue, words: offer.title, label: "\(offer.title) to answer it from the notch")
    }
}

enum LinkLook {
    static let symbol = "link"
    static let tint = Tint(Palette.blue, Palette.cyan, strength: 0.34), done = Tint(Palette.green, Palette.mint, strength: 0.3)
}
