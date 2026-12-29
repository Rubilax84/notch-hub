import AgentLink
import ClaudeProgram
import Foundation
import Programs

/// Has Claude Code put the hub's plugin into its settings, or take it out, by its own commands: its files are never written here.
public struct ClaudeLinker: AgentLinker {
    static let catalogue = "notch-hub-local", plugin = "notch-hub@" + catalogue

    /// Holds the catalogue and the plugin, as `build-app.sh` lays them out.
    private let folder: URL
    private let version: String
    private let profiles: @Sendable () -> [ClaudeProfile]
    private let programs: LocalPrograms
    private let limit: Duration

    /// `nil` where there is no plugin in `folder`. `limit` is for each command: about half a second is usual.
    public init?(folder: URL, profiles: @escaping @Sendable () -> [ClaudeProfile], programs: LocalPrograms = LocalPrograms(), limit: Duration = .seconds(30)) {
        struct Manifest: Decodable { let version: String }
        guard FileManager.default.fileExists(atPath: folder.appending(path: ".claude-plugin/marketplace.json").path),
              let data = try? Data(contentsOf: folder.appending(path: "plugin/.claude-plugin/plugin.json")),
              let manifest = try? JSONDecoder().decode(Manifest.self, from: data) else { return nil }
        self.folder = folder
        version = manifest.version
        self.profiles = profiles
        self.programs = programs
        self.limit = limit
    }

    public func logins() async -> [AgentLogin] {
        guard let claude = ClaudeProgram(programs) else { return [] }
        var logins: [AgentLogin] = []
        for profile in known() { // one after another: each is a program of some weight
            guard let list = await list(claude, profile) else { continue }
            logins.append(AgentLogin(id: profile.folder.path, name: profile.name, isLinked: list.runs(Self.plugin, version: version), isOutdated: list.runs(Self.plugin), isInUse: profile.isInUse))
        }
        return logins
    }

    public func absence() -> AgentAbsence { ClaudeProgram(programs) == nil ? .missing : known().isEmpty ? .unused : .silent }

    public func link(_ id: AgentLogin.ID) async -> Bool {
        guard let (claude, profile) = find(id) else { return false }
        // Both may be done more than once. The first also leads an older catalogue of this name to this folder.
        guard await run(["marketplace", "add", folder.path], claude, profile), await run(["install", Self.plugin], claude, profile) else { return false }
        if await isLinked(claude, profile) { return true }
        // A Claude that goes by a copy of its own keeps an old one until it is told.
        _ = await run(["update", Self.plugin], claude, profile)
        return await isLinked(claude, profile)
    }

    public func unlink(_ id: AgentLogin.ID) async -> Bool {
        guard let (claude, profile) = find(id) else { return false }
        _ = await run(["uninstall", Self.plugin], claude, profile)
        _ = await run(["marketplace", "remove", Self.catalogue], claude, profile)
        return await list(claude, profile)?.has(Self.plugin) == false
    }

    /// Claude would make a folder its own by being asked about it, so only those are asked about that are.
    private func known() -> [ClaudeProfile] {
        profiles().filter { FileManager.default.fileExists(atPath: $0.accountFile.path) }
            .sorted { ($0.name ?? "").localizedStandardCompare($1.name ?? "") == .orderedAscending }
    }

    private func find(_ id: AgentLogin.ID) -> (ClaudeProgram, ClaudeProfile)? {
        guard let claude = ClaudeProgram(programs), let profile = known().first(where: { $0.folder.path == id }) else { return nil }
        return (claude, profile)
    }

    private func list(_ claude: ClaudeProgram, _ profile: ClaudeProfile) async -> PluginList? {
        await claude.call(["plugin", "list", "--json"], for: profile, within: limit).answer().flatMap(PluginList.init)
    }

    private func isLinked(_ claude: ClaudeProgram, _ profile: ClaudeProfile) async -> Bool {
        await list(claude, profile)?.runs(Self.plugin, version: version) == true
    }

    private func run(_ arguments: [String], _ claude: ClaudeProgram, _ profile: ClaudeProfile) async -> Bool {
        await claude.call(["plugin"] + arguments, for: profile, within: limit).answer() != nil
    }
}
