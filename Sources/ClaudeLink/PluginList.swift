import Foundation

/// What `claude plugin list --json` says of one plugin.
struct PluginList {
    private struct Entry: Decodable {
        let id: String
        let scope: String?
        let enabled: Bool?
        let version: String?
        /// Of the folder it is read from, where Claude does not go by a copy of its own.
        let folderVersion: String?
        let errors: [String]?
    }

    private let entries: [Entry]

    /// `nil` when this is no such list.
    init?(_ printed: Data) {
        guard let entries = try? JSONDecoder().decode([Entry].self, from: printed) else { return nil }
        self.entries = entries
    }

    /// Whether it works in every session of the login, and is this very version, where one is named.
    func runs(_ plugin: String, version: String? = nil) -> Bool {
        entries.contains {
            $0.id == plugin && $0.scope == "user" && $0.enabled == true && ($0.errors ?? []).isEmpty
                && (version == nil || ($0.folderVersion ?? $0.version) == version)
        }
    }

    func has(_ plugin: String) -> Bool { entries.contains { $0.id == plugin && $0.scope == "user" } }
}
