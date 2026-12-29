import Foundation
import RemoteHosts

/// Puts the helper on a server and has the Claude there take in the plugin that starts it, by Claude's own commands.
public struct ClaudeServerInstaller: RemoteInstaller {
    static let plugin = "notch-hub-remote@notch-hub-remote"

    private let shell: any RemoteShell
    /// By the name the system there has for its kind of processor.
    private let helpers: [String: URL]
    private let limit: Duration

    /// `folder` has the helpers as `build-app.sh` lays them out. `nil` without them. `limit` is for each connection; a few seconds are usual.
    public init?(folder: URL, shell: any RemoteShell, limit: Duration = .seconds(240)) {
        helpers = Dictionary(uniqueKeysWithValues: [("x86_64", "x86_64"), ("aarch64", "aarch64"), ("arm64", "aarch64")].map { name, place in
            (name, folder.appending(path: "\(place)/notch-remote"))
        })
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
        let system = (look["system"] ?? "").split(separator: " ")
        guard system.count == 2 else { return .unclear }
        guard system[0] == "Linux" else { return .notLinux }
        guard let place = helpers[String(system[1])] else { return .unknownMachine }
        guard look["claude"]?.isEmpty == false else { return .noAgent }
        guard let helper = try? Data(contentsOf: place) else { return .helper }

        let words: ServerWords
        switch await ask(ServerScripts.setUp, host, input: Data("\(helper.count)\n".utf8) + helper) {
        case .success(let said): words = said
        case .failure(let failure): return failure.reason
        }
        if let failure = words.failure { return failure }
        guard words.isDone else { return .unclear }
        // Claude may have taken it in and yet not run it, as where it was switched off before.
        if let list = words["list"], PluginList(Data(list.utf8))?.runs(Self.plugin) == true { return nil }
        if words["was"] == "0" { _ = await remove(host) }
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
        case .said(_, .unreached): .failure(Unsaid(reason: .unreachable))
        case .said(let printed, .ended): .success(ServerWords(printed))
        case .givenUp: .failure(Unsaid(reason: .tooLong))
        }
    }
}
