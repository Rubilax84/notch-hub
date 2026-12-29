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
    let words: ConnectionWords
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
        .link(store, words.offer, isWanted: { preferences.answers && plugins.isOn("agents") }, isRefused: { [id] in preferences.offersOff.contains(id) }) {
            preferences.offersOff.insert(id)
        }
    }
}

/// What the settings say of an agent, and what the offer says in the hub.
struct ConnectionWords {
    let offer: LinkWords
    /// What is looked for on this Mac.
    let program: String
    /// To be looked at when nothing comes though it is connected, where the hub cannot see that by itself.
    var ifNothingComes: String?

    static let claude = ConnectionWords(offer: .claude, program: "Claude Code")
    static let codex = ConnectionWords(offer: .codex, program: "Codex", ifNothingComes: "trust the hook in Codex")
}

extension LinkWords {
    static let claude = LinkWords(
        agent: "Claude", gain: "Answer requests, questions and plans here",
        purpose: "When Claude asks for permission, has a question or shows you a plan, the notch opens with it, and you answer there.",
        afterwards: "Works in sessions you start from now on", note: "It works in sessions you start afterwards."
    )
    static let codex = LinkWords(
        agent: "Codex", gain: "Allow or deny its requests right here",
        purpose: "When Codex asks for permission, the notch opens with the request, and you allow or deny it there.",
        afterwards: "Start it anew and choose to trust the hook",
        note: "At its next start Codex asks whether to trust the new hook. It works once you do. While the notch asks, for 20 seconds at most, Codex waits with its own question. Some requests can only be answered in Codex; the notch then says so."
    )
}
