import ClaudeLink
import ClaudeProgram
import Foundation
import HubKit
import LinkFeature

extension LinkStore {
    /// Links Claude Code by the plugin that build-app.sh puts beside the app. Without it, there is nothing to link with.
    static func claude() -> LinkStore {
        LinkStore(ClaudeLinker(folder: Bundle.main.bundleURL.deletingLastPathComponent()) { ClaudeProfile.all() })
    }
}

extension HubModule {
    /// Not a plugin of its own in the settings: it is a part of answering, and gone once that works.
    static func claudeOffer(_ store: LinkStore, _ plugins: Plugins, _ preferences: Preferences) -> HubModule {
        .link(store, agent: "Claude", isWanted: { preferences.offersClaude && preferences.answers && plugins.isOn("agents") }) { preferences.offersClaude = false }
    }
}
