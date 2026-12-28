import ClaudeLink
import ClaudeProgram
import CodexLink
import Foundation
import HubKit
import LinkFeature

/// An agent whose requests can come to the notch, and the way to have them come.
@MainActor
struct AgentConnection: Identifiable {
    /// The settings remember by this that it is not to be offered: it never changes.
    let id: String
    let words: LinkWords
    let store: LinkStore

    /// By the plugins on the shelf. Without them, there is nothing to connect with.
    static func all(_ shelf: Shelf = Shelf()) -> [AgentConnection] {
        guard shelf.stays else { return [] }
        let folder = shelf.folder
        return [
            AgentConnection(id: "claude", words: .claude, store: LinkStore(ClaudeLinker(folder: folder) { ClaudeProfile.all() })),
            AgentConnection(id: "codex", words: .codex, store: LinkStore(CodexLinker(folder: folder.appending(path: "codex", directoryHint: .isDirectory)))),
        ]
    }

    /// Not a plugin of its own in the settings: it is a part of answering, and gone once that works.
    func offer(_ plugins: Plugins, _ preferences: Preferences) -> HubModule {
        .link(store, words, isWanted: { [id] in !preferences.offersOff.contains(id) && preferences.answers && plugins.isOn("agents") }) {
            preferences.offersOff.insert(id)
        }
    }
}

extension LinkWords {
    static let claude = LinkWords(agent: "Claude", afterwards: "In sessions you start from now on", note: "It works in sessions you start afterwards.")
    static let codex = LinkWords(
        agent: "Codex", afterwards: "Start it anew and choose to trust the hook",
        note: "At its next start Codex asks whether to trust the new hook. It works once you do. While the notch asks, for 20 seconds at most, Codex waits with its own question."
    )
}
