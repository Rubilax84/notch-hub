import Core
import CryptoKit
import Foundation
@testable import HookRequests
import Testing
import TestSupport

/// The files as they lie in the repository.
enum Repository {
    static let root = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../..").standardizedFileURL
    static func text(_ path: String) throws -> String { try String(contentsOf: root.appending(path: path), encoding: .utf8) }
}

/// The first to be done with a request is the hub, then the hook, then the agent. In any other order a card would stand for something that nobody waits for.
struct HookTimesTests {
    private struct Hooks: Decodable {
        struct Group: Decodable { let matcher: String?; let hooks: [Hook] }
        struct Hook: Decodable { let command: String; let args: [String]?; let timeout: Int }
        let hooks: [String: [Group]]
    }

    /// Of the plugin that is laid out beside the app, and of the one for servers.
    private static let ofClaude = ["scripts/build-app.sh", "helper/plugin/claude/hooks.json"]

    private func hook(_ path: String, for event: String = "PermissionRequest") throws -> Hooks.Hook { try #require(group(path, for: event).hooks.first) }

    private func group(_ path: String, for event: String) throws -> Hooks.Group {
        var text = try Repository.text(path)
        if path.hasSuffix(".sh") { text = try #require(text.components(separatedBy: "\"$plugin/hooks/hooks.json\" <<'P'\n").last?.components(separatedBy: "\nP\n").first) }
        return try #require(JSONDecoder().decode(Hooks.self, from: Data(text.utf8)).hooks[event]?.first)
    }

    @Test(arguments: ofClaude)
    func theHubIsDoneBeforeTheHookAndTheHookBeforeClaude(path: String) async throws {
        let hook = try hook(path), words = (hook.args ?? []) + hook.command.split(separator: " ").map(String.init)
        let told = try #require(words.firstIndex(of: "--patience").map { words[$0 + 1] }), waits = try #require(Int(told))
        #expect(hook.timeout >= waits + 10, "Claude would end the hook first")
        let patience = try #require(HookRequestSource.patience(told: told))
        #expect(patience <= .seconds(waits - 10), "the hook would give up first")

        // By the times the app has: a plan has its ten minutes, and what came with it still has a minute afterwards.
        let clock = TestClock(), broker = RequestBroker(clock: clock), start = clock.now
        for ask in [Ask.plan(Plan(text: "1. a", file: "/p.md")), .leave([])] {
            let request = PermissionRequest(source: .test, sessionID: nil, folder: nil, tool: nil, ask: ask)
            await broker.admit(IncomingRequest(id: RequestID(), request: request, patience: patience, reply: FakeReply()))
        }
        var cards = await broker.snapshots().makeAsyncIterator()
        let all = try #require(await cards.next())
        #expect(all.map(\.kind) == [.answerable(deadline: start + .seconds(600)), .answerable(deadline: start + patience)] && patience >= .seconds(660))
    }

    @Test func bothPluginsOfClaudeSayTheSame() throws {
        let hooks = try Self.ofClaude.map { try hook($0) }
        #expect(hooks[0].args == ["--patience", "670"] && hooks[1].command.hasSuffix(" hook --patience 670") && hooks[0].timeout == hooks[1].timeout)
    }

    /// Both cut off what was said, and are over long before that limit.
    @Test func bothPluginsOfClaudeTellOfAStoppedTurnInTheSameWay() throws {
        let hooks = try Self.ofClaude.map { try hook($0, for: "StopFailure") }
        #expect(hooks[0].args == ["--stopped"] && hooks[0].command.hasSuffix("/helper/notch-hook") && hooks[1].command.hasSuffix(" hook --stopped"))
        #expect(hooks.map(\.timeout) == [10, 10])
    }

    /// Without a matcher: whoever has broken it off, the hub is told of it.
    @Test func bothPluginsOfClaudeTellOfATurnThatWasBrokenOffInTheSameWay() throws {
        let hooks = try Self.ofClaude.map { try hook($0, for: "Interrupt") }
        #expect(hooks[0].args == ["--interrupted"] && hooks[0].command.hasSuffix("/helper/notch-hook") && hooks[1].command.hasSuffix(" hook --interrupted"))
        #expect(try hooks.map(\.timeout) == [10, 10] && Self.ofClaude.allSatisfy { try group($0, for: "Interrupt").matcher == nil })
    }

    /// At each word of the user and at the end of each turn. What they print the first of them would be told to Claude: they print nothing.
    @Test(arguments: ["UserPromptSubmit", "Stop"]) func bothPluginsOfClaudeTellHowASessionWorksInTheSameWay(event: String) throws {
        let hooks = try Self.ofClaude.map { try hook($0, for: event) }
        #expect(hooks[0].args == ["--mode"] && hooks[0].command.hasSuffix("/helper/notch-hook") && hooks[1].command.hasSuffix(" hook --mode"))
        #expect(hooks.map(\.timeout) == [10, 10])
    }

    /// The Claude app and its tools are on this Mac. A hook without its tool would run after everything Claude does.
    @Test func onlyTheAppsOwnToolTellsOfAQuestion() throws {
        let group = try group(Self.ofClaude[0], for: "PostToolUse")
        #expect(group.matcher == "mcp__ccd_turn__wrap_up" && group.hooks.map(\.args) == [["--asked"]] && group.hooks.map(\.timeout) == [10])
    }

    /// Codex has its user trust the program and the texts of its plugin as they are. Whoever changes one of these has every user of Codex asked again, and
    /// "Update Codex Connection" offered to each. Where that is meant, the new value goes here and a word about it into the news of the version.
    /// Its program is built of `Sources/Hook` and `Sources/Transport` without `TELLS_PATIENCE`: lines that are only comments make no difference to it.
    @Test func whatTheUserHasTrustedInCodexStaysAsItIs() throws {
        #expect(try Self.digest(of: ["Sources/Hook", "Sources/Transport"].flatMap(Self.sources).map(Repository.text)) == "43402beb68f48ae1")
        let script = try Repository.text("scripts/build-app.sh"), start = try #require(script.range(of: "\ncodex=$shelf/codex\n"))
        let end = try #require(script.range(of: "\n[ -z \"${TO_GIVE_AWAY:-}\" ] || seal\n", range: start.upperBound..<script.endIndex))
        let helper = try #require(script.components(separatedBy: "\nlay_helper() {").last?.components(separatedBy: "\n}\n").first)
        #expect(Self.digest(of: [String(script[start.upperBound..<end.lowerBound]), helper]) == "dda82e8c81a08bfb")
        let server = try ["hooks", "marketplace", "plugin"].map { try Repository.text("helper/plugin/codex/\($0).json") }
        #expect(Self.digest(of: server) == "eaa7e1b879c44082")
    }

    private static func sources(in folder: String) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: Repository.root.appending(path: folder).path).filter { $0.hasSuffix(".swift") }.sorted().map { "\(folder)/\($0)" }
    }

    private static func digest(of texts: [String]) -> String {
        let lines = texts.flatMap { $0.split(separator: "\n") }.filter { !["//", "#"].contains(where: $0.drop { $0 == " " }.hasPrefix) || $0.hasPrefix("#if") }
        return SHA256.hash(data: Data(lines.joined(separator: "\n").utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }
}
