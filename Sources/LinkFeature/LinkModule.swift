import AgentLink
import HubKit
import HubStyle
import NotchShell
import Observation
import SwiftUI

/// What the offer says of one agent.
public struct LinkWords: Equatable, Sendable {
    public let agent: String
    /// What it is good for, on one line.
    public let gain: String
    /// The same at length: when the notch opens, and what is done there.
    public let purpose: String
    /// What the user has to know once it is connected, on one line.
    public let afterwards: String
    /// That at length, before they say yes.
    public let note: String

    public init(agent: String, gain: String, purpose: String, afterwards: String, note: String) {
        self.agent = agent
        self.gain = gain
        self.purpose = purpose
        self.afterwards = afterwards
        self.note = note
    }

    public var title: String { "Connect \(agent)" }
}

extension HubModule {
    /// Offers to bring an agent's requests to the notch, for as long as none come and `isWanted`. `refuse` ends the offer for good, and `isRefused` afterwards.
    public static func link(
        _ store: LinkStore, _ words: LinkWords, isWanted: @escaping @MainActor @Sendable () -> Bool, isRefused: @escaping @MainActor @Sendable () -> Bool, refuse: @escaping () -> Void
    ) -> HubModule {
        let changes = ModuleChanges()
        let offer: @MainActor @Sendable () -> LinkOffer? = { LinkOffer(store, words, isWanted: isWanted(), isRefused: isRefused()) }
        return HubModule(
            id: ID("link \(words.agent)"), name: words.agent, changes: changes,
            run: {
                async let look: Void = store.look()
                async let telling: Void = follow(offer, store, changes)
                _ = await (look, telling)
            },
            glance: { store.isSeen ? nil : offer().flatMap(Glance.init) },
            happenings: { !store.isSeen && offer()?.state == .open ? [Happening("offer", .news, Palette.blue)] : [] },
            section: ModuleSection(tiles: { offer().map { [.link($0, store, refuse: refuse)] } ?? [] }, seen: { store.closed(); changes.tell() }) { _ in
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

    let words: LinkWords
    let state: State
    /// It is linked already, with the plugin of an earlier hub.
    let isUpdate: Bool
    var agent: String { words.agent }

    /// `nil` when there is nothing to offer. A refusal is meant for connecting: what is connected all the same has to be kept working.
    @MainActor
    init?(_ store: LinkStore, _ words: LinkWords, isWanted: Bool, isRefused: Bool) {
        self.words = words
        isUpdate = store.offered?.isOutdated == true
        if let login = store.offered {
            guard isWanted, isUpdate || !isRefused else { return nil }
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
        case .open, .failed: isUpdate ? "Update \(agent) Connection" : words.title
        case .working: isUpdate ? "Updating \(agent) connection…" : "Connecting \(agent)…"
        case .done: "\(agent) is connected"
        }
    }

    var detail: String {
        switch state {
        case .open, .working: isUpdate ? "It is from an earlier Notch Hub" : words.gain
        case .failed: "It did not work. Try again"
        case .done: words.afterwards
        }
    }

    /// Said once it is done: without a session nothing of the agent is in the hub, and that would look as if it had not worked.
    var outlook: String? { state == .done ? "Its sessions show here while they run" : nil }

    /// What the button says that brings it about.
    var consent: String { state == .failed ? "Try Again" : isUpdate ? "Update" : "Connect" }

    /// Whether a click can bring it about.
    var canAccept: Bool { state == .open || state == .failed }
    /// An update cannot be refused, only the connection as a whole, in the settings.
    var canRefuse: Bool { canAccept && !isUpdate }
}

extension Glance {
    /// Until the hub has been opened once: only then does the user know of it.
    init?(_ offer: LinkOffer) {
        guard offer.state == .open else { return nil }
        self.init(
            urgency: .news, symbol: LinkLook.symbol, color: Palette.sky, words: offer.title, label: offer.isUpdate ? offer.title : "\(offer.title) to answer it from the notch",
            note: Note(id: offer.title, title: offer.title, state: "New", color: Palette.sky)
        )
    }
}

enum LinkLook {
    static let symbol = "link"
    static let tint = Tint(Palette.blue, Palette.cyan, strength: 0.34), done = Tint(Palette.green, Palette.mint, strength: 0.3)
}
