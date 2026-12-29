import Foundation
@testable import notch_hook_claude
import Testing
import TestSupport
@testable import Transport

private let told = #"{"session_id":"0b5e-a_1","cwd":"/w","hook_event_name":"StopFailure","error":"rate_limit","error_details":"429 Too Many","last_assistant_message":"API Error \"secret\""}"#

struct StopWordTests {
    private func left(_ text: String) -> String? { StopWord(Data(text.utf8)).map { String(decoding: $0.message, as: UTF8.self) } }

    /// The same bytes stand in the tests of the helper for servers and of whoever reads them.
    @Test func onlyWhoseItWasAndTheWordAreLeft() {
        #expect(left(told) == #"{"session_id":"0b5e-a_1","error":"rate_limit"}"#)
        #expect(left(told.replacing("rate_limit", with: "a_new_1")) == #"{"session_id":"0b5e-a_1","error":"a_new_1"}"#)
        #expect(left(told.replacing(#""cwd""#, with: #""agent_id":null,"cwd""#)) == #"{"session_id":"0b5e-a_1","error":"rate_limit"}"#)
        #expect((try? Envelope(decoding: Data(left(told)!.utf8))) == nil, "an earlier app would make a card of it")
    }

    @Test(arguments: ["Your balance is low", #"a\"b"#, "", String(repeating: "a", count: 41)])
    func aTextInThePlaceOfTheWordStaysHere(text: String) {
        #expect(left(#"{"hook_event_name":"StopFailure","session_id":"s","error":"\#(text)"}"#) == #"{"session_id":"s"}"#)
        #expect(left(#"{"hook_event_name":"StopFailure","session_id":"s"}"#) == #"{"session_id":"s"}"#)
    }

    @Test(arguments: [
        "", "{}", "junk", #"{"hook_event_name":"Stop","session_id":"s"}"#, #"{"session_id":"s","error":"rate_limit"}"#, #"{"hook_event_name":"StopFailure","error":"rate_limit"}"#,
        #"{"hook_event_name":"StopFailure","session_id":"a b"}"#, #"{"hook_event_name":"StopFailure","session_id":""}"#,
        #"{"hook_event_name":"StopFailure","session_id":"s","agent_id":"a1","error":"rate_limit"}"#,
    ])
    func whateverIsNoSuchEndIsNothing(text: String) { #expect(left(text) == nil) }
}

/// The program with the line of the plugin for a turn that was stopped.
@Suite(.timeLimit(.minutes(1)))
struct StopHelperTests {
    private let scratch: ScratchFolder

    init() throws { scratch = try ScratchFolder() }

    private func tell(_ text: String, requirement: String? = nil) throws -> HelperRun {
        let helper = try HelperRun(of: "notch-hook-claude", ["--stopped"], in: scratch, requirement: requirement ?? ownRequirement(), environment: ["CLAUDE_CONFIG_DIR": "/x"])
        helper.send(Data(text.utf8))
        return helper
    }

    private func expectSilence(_ helper: HelperRun) async {
        let result = await helper.result()
        #expect(result.printed.isEmpty && result.complained.isEmpty && result.status == 0 && !result.wasKilled)
    }

    /// The app says nothing to it, and it is over: it would else stand for as long as a card.
    @Test func tellsTheAppAndEnds() async throws {
        let server = try SocketServer(in: SocketFolder(scratch.url))
        defer { server.stop() }
        await expectSilence(try tell(told))
        var events = server.events.makeAsyncIterator()
        guard case .received(let connection, let message) = await events.next(), case .closed(connection.id) = await events.next() else { Issue.record("nothing was told"); return }
        #expect(String(decoding: message, as: UTF8.self) == #"{"session_id":"0b5e-a_1","error":"rate_limit"}"#)
    }

    @Test func prooflessAndForeignAppsAreToldNothing() async throws {
        let server = try SocketServer(in: SocketFolder(scratch.url))
        await expectSilence(try tell(told, requirement: foreignRequirement))
        await expectSilence(try tell(told, requirement: "nonsense"))
        await expectSilence(try tell(#"{"hook_event_name":"StopFailure","session_id":"s","agent_id":"a"}"#))
        server.stop()
        for await event in server.events { Issue.record("told of \(event)") }
    }

    @Test func endsWhereNobodyListens() async throws { await expectSilence(try tell(told)) }

    /// `nc` is Apple's and proves itself by a certificate; it takes the bytes and never says that it has read them.
    @Test func doesNotWaitForAnAppThatHangs() async throws {
        let process = Process(), folder = SocketFolder(scratch.url)
        process.executableURL = URL(filePath: "/usr/bin/nc")
        process.arguments = ["-l", "-U", folder.socketPath]
        (process.standardInput, process.standardOutput) = (Pipe(), Pipe())
        try process.run()
        defer { process.terminate() }
        #expect(await eventually { FileManager.default.fileExists(atPath: folder.socketPath) })
        let start = ContinuousClock.now
        await expectSilence(try tell(told, requirement: #"identifier "com.apple.nc" and anchor apple"#))
        #expect(start.duration(to: .now) < .seconds(20))
    }
}
