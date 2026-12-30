import Foundation
import RemoteHosts

/// Puts the helper on a server and has the agents there take in the plugin that starts it, each by its own commands.
public struct ServerInstaller: RemoteInstaller {
    private static let places = [
        "Linux x86_64": "x86_64", "Linux aarch64": "aarch64", "Linux arm64": "aarch64",
        "Darwin x86_64": "mac", "Darwin arm64": "mac", // one program for both
    ]

    /// The first look changes nothing and is done in seconds, also where the user's shell takes all the time it is given.
    private static let longestLook = Duration.seconds(60)

    private let agents: [ServerAgent]
    private let shell: any RemoteShell
    /// By what `uname -sm` says there.
    private let helpers: [String: URL]
    private let limit: Duration

    /// `folder` has the helpers as `build-app.sh` lays them out. `nil` without them. `limit` is for each connection; a few seconds are usual.
    public init?(folder: URL, agents: [ServerAgent], shell: any RemoteShell, limit: Duration = .seconds(240)) {
        helpers = Self.places.mapValues { folder.appending(path: "\($0)/notch-remote") }
        guard helpers.values.allSatisfy({ FileManager.default.isReadableFile(atPath: $0.path(percentEncoded: false)) }) else { return nil }
        self.agents = agents
        self.shell = shell
        self.limit = limit
    }

    public func setUp(_ host: RemoteHost) async -> SetUpFailure? {
        let look: ServerWords
        switch await self.look(at: host) {
        case .success(let words): look = words
        case .failure(let failure): return failure.reason
        }
        let system = look["system"] ?? "", words = system.split(separator: " ")
        guard words.count == 2 else { return .unclear }
        guard let place = helpers[system] else {
            return helpers.keys.contains { $0.hasPrefix("\(words[0]) ") } ? .unknownMachine : .unknownSystem
        }
        let there = agents.filter { look[$0.word]?.isEmpty == false }
        guard !there.isEmpty else { return .noAgent }
        guard let helper = try? Data(contentsOf: place) else { return .helper }

        switch await ask(ServerScripts(agents: agents).setUp, host, input: Data("\(helper.count)\n".utf8) + helper) {
        case .success(let said):
            if let failure = said.failure(of: there) { return failure }
            return said.isDone ? await settle(host, there, said) : .unclear
        case .failure(let failure): return if case .unreachable = failure.reason { .broken } else { failure.reason } // it was reached a moment ago
        }
    }

    /// An agent may have taken it in and yet not run it, as where it was switched off before. What was not there before is taken back then.
    private func settle(_ host: RemoteHost, _ there: [ServerAgent], _ said: ServerWords) async -> SetUpFailure? {
        let idle = there.filter { !$0.runs(ServerScripts.plugin, Data((said[$0.word] ?? "").utf8)) }, names = idle.map(\.name)
        guard !idle.isEmpty else { return nil }
        if idle.count == there.count {
            if said["was"] == "0" { _ = await remove(host) }
            return .plugin(names)
        }
        let had = Set((said["had"] ?? "").split(separator: " ").map(String.init))
        let new = idle.filter { !had.contains($0.word) && said[$0.word]?.isEmpty == false }
        if !new.isEmpty { _ = await ask(ServerScripts(agents: new).giveUp, host) }
        return .without(names)
    }

    public func remove(_ host: RemoteHost) async -> SetUpFailure? {
        switch await ask(ServerScripts(agents: agents).remove, host) {
        case .success(let words): words.failure(of: agents) ?? (words.isDone ? nil : .unclear)
        case .failure(let failure): failure.reason
        }
    }

    /// Twice where nothing comes back: the second goes by a connection of its own.
    private func look(at host: RemoteHost) async -> Result<ServerWords, Unsaid> {
        let command = ServerScripts(agents: agents).look, limit = min(limit, Self.longestLook), first = await ask(command, host, within: limit)
        guard case .failure(let failure) = first, failure.reason == .tooLong, !Task.isCancelled else { return first }
        return await ask(command, host, within: limit)
    }

    private struct Unsaid: Error { let reason: SetUpFailure }

    private func ask(_ command: RemoteCommand, _ host: RemoteHost, input: Data = Data(), within limit: Duration? = nil) async -> Result<ServerWords, Unsaid> {
        switch await shell.run(command, on: host, input: input, within: limit ?? self.limit) {
        case .said(_, .unreached(let obstacle)): .failure(Unsaid(reason: .unreachable(obstacle)))
        case .said(let printed, .ended): .success(ServerWords(printed))
        case .givenUp: .failure(Unsaid(reason: .tooLong))
        }
    }
}
