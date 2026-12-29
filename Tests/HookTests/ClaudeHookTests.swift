@testable import notch_hook_claude
import Foundation
import Testing
import TestSupport
@testable import Transport

struct PatienceTests {
    @Test(arguments: [
        ([], nil, []), (["/f"], nil, ["/f"]), (["--patience", "670", "/f"], 670, ["/f"]), (["--patience", "670"], 670, []),
        (["--patience", "long", "/f"], nil, ["/f"]), (["--patience"], nil, []), (["/f", "--patience", "670"], nil, ["/f", "--patience", "670"]),
    ] as [([String], Int?, [String])])
    func isWhatTheLineOfThePluginSays(given: [String], seconds: Int?, rest: [String]) {
        var words = given[...]
        let patience = Patience(from: &words)
        #expect(Array(words) == rest)
        #expect(patience.limit(or: .seconds(70)) == .seconds(seconds ?? 70))
        #expect(patience.told(in: ["PATH": "/bin", "NOTCH_PATIENCE": "9"]) == ["PATH": "/bin"].merging(seconds.map { ["NOTCH_PATIENCE": String($0)] } ?? [:]) { $1 },
                "a project could set the variable")
    }
}

/// The program as Claude runs it, with the line of the plugin and with that of an earlier one.
@Suite(.timeLimit(.minutes(1)))
struct ClaudeHelperTests {
    private let scratch: ScratchFolder
    private let request = Data(#"{"hook_event_name":"PermissionRequest"}"#.utf8)

    init() throws { scratch = try ScratchFolder() }

    private func run(_ words: [String]) throws -> HelperRun {
        let environment = ["CLAUDE_CODE_ENTRYPOINT": "cli", "NOTCH_PATIENCE": "9", "NOTCH_AGENT": "codex", "SECRET": "x"]
        return try HelperRun(of: "notch-hook-claude", words, in: scratch, requirement: ownRequirement(), environment: environment)
    }

    @Test(arguments: [([], nil), (["--patience", "670"], "670")] as [([String], String?)])
    func tellsHowLongItWaitsAndPrintsWhatTheAppSays(words: [String], told: String?) async throws {
        let server = try SocketServer(in: SocketFolder(scratch.url))
        defer { server.stop() }
        let helper = try run(words)
        helper.send(request)
        var events = server.events.makeAsyncIterator()
        guard case .received(let connection, let payload) = await events.next() else { Issue.record("no request"); return }
        var labels = ["CLAUDE_CODE_ENTRYPOINT": "cli"]
        labels["NOTCH_PATIENCE"] = told
        #expect(try Envelope(decoding: payload) == Envelope(body: request, labels: labels))
        #expect(await connection.reply(Data("yes".utf8)) == .complete)
        let result = await helper.result()
        #expect(result.printed == Data("yes".utf8) && result.complained.isEmpty && result.status == 0 && !result.wasKilled)
    }

    /// By a second of the real clock: the time on the line is the time it waits.
    @Test func givesUpInSilenceWhenItsTimeIsUp() async throws {
        let server = try SocketServer(in: SocketFolder(scratch.url))
        defer { server.stop() }
        let helper = try run(["--patience", "1"])
        helper.send(request)
        var events = server.events.makeAsyncIterator()
        guard case .received(let connection, _) = await events.next(), case .closed(connection.id) = await events.next() else { Issue.record("it did not end"); return }
        let result = await helper.result()
        #expect(result.printed.isEmpty && result.complained.isEmpty && result.status == 0 && !result.wasKilled)
    }

    @Test(arguments: [SIGTERM, SIGINT, SIGHUP])
    func stopsAtOnceWhenClaudeIsAnsweredElsewhere(signal: Int32) async throws {
        let server = try SocketServer(in: SocketFolder(scratch.url))
        defer { server.stop() }
        let helper = try run(["--patience", "670"])
        helper.send(request)
        var events = server.events.makeAsyncIterator()
        guard case .received(let connection, _) = await events.next() else { Issue.record("no request"); return }
        kill(helper.process.processIdentifier, signal)
        guard case .closed(connection.id) = await events.next() else { Issue.record("no end"); return }
        let result = await helper.result()
        #expect(result.printed.isEmpty && result.complained.isEmpty && result.status == 0 && !result.wasKilled)
    }
}
