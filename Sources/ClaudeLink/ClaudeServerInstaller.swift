import Foundation
import RemoteHosts

/// Puts the helper on a server and has the Claude there take in the plugin that starts it, by Claude's own commands.
public struct ClaudeServerInstaller: RemoteInstaller {
    static let plugin = "notch-hub-remote@notch-hub-remote"

    private static let places = [
        "Linux x86_64": "x86_64", "Linux aarch64": "aarch64", "Linux arm64": "aarch64",
        "Darwin x86_64": "mac", "Darwin arm64": "mac", // one program for both
    ]

    private let shell: any RemoteShell
    /// By what `uname -sm` says there.
    private let helpers: [String: URL]
    private let limit: Duration

    /// `folder` has the helpers as `build-app.sh` lays them out. `nil` without them. `limit` is for each connection; a few seconds are usual.
    public init?(folder: URL, shell: any RemoteShell, limit: Duration = .seconds(240)) {
        helpers = Self.places.mapValues { folder.appending(path: "\($0)/notch-remote") }
        guard helpers.values.allSatisfy({ FileManager.default.isReadableFile(atPath: $0.path(percentEncoded: false)) }) else { return nil }
        self.shell = shell
        self.limit = limit
    }

    public func setUp(_ host: RemoteHost) async -> SetUpFailure? {
        let look: ServerWords
        switch await ask(ServerScripts.look, host) {
        case .success(let words): look = words
        case .failure(let failure): return failure.reason
        }
        let system = look["system"] ?? "", words = system.split(separator: " ")
        guard words.count == 2 else { return .unclear }
        guard let place = helpers[system] else {
            return helpers.keys.contains { $0.hasPrefix("\(words[0]) ") } ? .unknownMachine : .unknownSystem
        }
        guard look["claude"]?.isEmpty == false else { return .noAgent }
        guard let helper = try? Data(contentsOf: place) else { return .helper }

        let said: ServerWords
        switch await ask(ServerScripts.setUp, host, input: Data("\(helper.count)\n".utf8) + helper) {
        case .success(let words): said = words
        case .failure(let failure): return failure.reason
        }
        if let failure = said.failure { return failure }
        guard said.isDone else { return .unclear }
        // Claude may have taken it in and yet not run it, as where it was switched off before.
        if let list = said["list"], PluginList(Data(list.utf8))?.runs(Self.plugin) == true { return nil }
        if said["was"] == "0" { _ = await remove(host) }
        return .plugin
    }

    public func remove(_ host: RemoteHost) async -> SetUpFailure? {
        switch await ask(ServerScripts.remove, host) {
        case .success(let words): words.failure ?? (words.isDone ? nil : .unclear)
        case .failure(let failure): failure.reason
        }
    }

    private struct Unsaid: Error { let reason: SetUpFailure }

    private func ask(_ command: RemoteCommand, _ host: RemoteHost, input: Data = Data()) async -> Result<ServerWords, Unsaid> {
        switch await shell.run(command, on: host, input: input, within: limit) {
        case .said(_, .unreached(let obstacle)): .failure(Unsaid(reason: .unreachable(obstacle)))
        case .said(let printed, .ended): .success(ServerWords(printed))
        case .givenUp: .failure(Unsaid(reason: .tooLong))
        }
    }
}
