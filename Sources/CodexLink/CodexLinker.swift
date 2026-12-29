import AgentLink
import Foundation
import Programs

/// Has Codex put the hub's plugin into its settings, or take it out, by its own commands: its files are never written here.
/// The hook of the plugin runs only once the user has trusted it in Codex, which asks for that at its next start.
public struct CodexLinker: AgentLinker {
    static let catalogue = "notch-hub-local", plugin = "notch-hub@" + catalogue
    /// Codex has one login, in its usual folder.
    static let login = "codex"

    /// Holds the catalogue and the plugin, as `build-app.sh` lays them out.
    private let folder: URL
    private let version: String
    private let programs: LocalPrograms
    private let limit: Duration

    /// `nil` where there is no plugin in `folder`. `limit` is for each command.
    public init?(folder: URL, programs: LocalPrograms = LocalPrograms(), limit: Duration = .seconds(30)) {
        struct Manifest: Decodable { let version: String }
        guard FileManager.default.fileExists(atPath: folder.appending(path: ".agents/plugins/marketplace.json").path),
              let data = try? Data(contentsOf: folder.appending(path: "plugin/.codex-plugin/plugin.json")),
              let manifest = try? JSONDecoder().decode(Manifest.self, from: data) else { return nil }
        self.folder = folder
        version = manifest.version
        self.programs = programs
        self.limit = limit
    }

    public func logins() async -> [AgentLogin] {
        guard let list = await list() else { return [] }
        return [AgentLogin(id: Self.login, name: nil, isLinked: list.runs(Self.plugin, version: version), isOutdated: list.runs(Self.plugin))]
    }

    public func link(_ id: AgentLogin.ID) async -> Bool {
        if await !run(["marketplace", "add", folder.path]) {
            // Known from another folder, where an older hub was.
            guard await run(["marketplace", "remove", Self.catalogue]), await run(["marketplace", "add", folder.path]) else { return false }
        }
        _ = await run(["add", Self.plugin]) // also brings an older copy up to date; what became of it the list tells
        return await list()?.runs(Self.plugin, version: version) == true
    }

    public func unlink(_ id: AgentLogin.ID) async -> Bool {
        _ = await run(["remove", Self.plugin])
        _ = await run(["marketplace", "remove", Self.catalogue])
        return await list()?.has(Self.plugin) == false
    }

    /// Of our own catalogue only: for the others Codex 0.180 asks its server, and where that does not answer it waits for minutes.
    private func list() async -> PluginList? { await call(["list", "--json", "--marketplace", Self.catalogue]).flatMap(PluginList.init) }
    private func run(_ arguments: [String]) async -> Bool { await call(arguments) != nil }

    /// `nil` also where there is no Codex, or it has never been used: it would make its folder by being asked.
    private func call(_ arguments: [String]) async -> Data? {
        guard let codex = programs.find("codex"), FileManager.default.fileExists(atPath: programs.home.appending(path: ".codex").path) else { return nil }
        return await ProgramCall(codex, ["plugin"] + arguments, environment: programs.environment(for: codex), within: limit).answer()
    }
}

/// What `codex plugin list --json` says.
private struct PluginList {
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
