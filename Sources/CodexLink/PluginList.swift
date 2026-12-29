import Foundation

/// What `codex plugin list --json` says.
struct PluginList {
    private struct Printed: Decodable { let installed: [Entry] }
    private struct Entry: Decodable {
        let pluginId: String
        let version: String?
        let enabled: Bool?
    }

    private let entries: [Entry]

    init?(_ printed: Data) {
        guard let list = try? JSONDecoder().decode(Printed.self, from: printed) else { return nil }
        entries = list.installed
    }

    func has(_ plugin: String) -> Bool { entries.contains { $0.pluginId == plugin } }
    /// Whether it is switched on, and is this very version, where one is named.
    func runs(_ plugin: String, version: String? = nil) -> Bool {
        entries.contains { $0.pluginId == plugin && $0.enabled == true && (version == nil || $0.version == version) }
    }
}
