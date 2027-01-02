import Foundation
@testable import notch_hook_claude
import Testing
import TestSupport
@testable import Transport

/// As Claude Code 2.1.358 has said it at Esc.
private let told = #"{"session_id":"0b5e-a_1","cwd":"/w","permission_mode":"default","hook_event_name":"Interrupt","source":"user","reason":"permission_denied","via":"terminal"}"#

struct InterruptWordTests {
    private func left(_ text: String) -> String? { InterruptWord(Data(text.utf8)).map { String(decoding: $0.message, as: UTF8.self) } }

    /// The same bytes stand in the tests of the helper for servers and of whoever reads them.
    @Test func onlyWhoseItWasAndWhetherTheUserDidItAreLeft() {
        #expect(left(told) == #"{"interrupted_in":"0b5e-a_1","by":"user"}"#)
        #expect(left(told.replacing(#""cwd""#, with: #""agent_id":null,"cwd""#)) == #"{"interrupted_in":"0b5e-a_1","by":"user"}"#)
        #expect((try? Envelope(decoding: Data(left(told)!.utf8))) == nil, "an earlier app would make a card of it")
    }

    @Test(arguments: [#""session""#, #""system""#, #""User""#, #""users""#, #""""#, "7", "null", #"["user"]"#]) func whoeverElseItWasIsNotTheUser(source: String) {
        #expect(left(told.replacing(#""user""#, with: source)) == #"{"interrupted_in":"0b5e-a_1","by":"other"}"#)
        #expect(left(#"{"hook_event_name":"Interrupt","session_id":"s"}"#) == #"{"interrupted_in":"s","by":"other"}"#)
    }

    @Test(arguments: [
        "", "{}", "junk", #"{"hook_event_name":"Stop","session_id":"s","source":"user"}"#, #"{"hook_event_name":"StopFailure","session_id":"s","source":"user"}"#,
        #"{"session_id":"s","source":"user"}"#, #"{"hook_event_name":"Interrupt","source":"user"}"#, #"{"hook_event_name":"Interrupt","session_id":"a b","source":"user"}"#,
        #"{"hook_event_name":"Interrupt","session_id":"s","agent_id":"a1","source":"user"}"#,
    ])
    func whateverIsNoSuchEndIsNothing(text: String) { #expect(left(text) == nil) }

    /// The program with the line of the plugin. That it is silent and waits for nobody is the same for all that is only told: `StopHelperTests`.
    @Test(.timeLimit(.minutes(1))) func tellsTheAppAndEnds() async throws {
        let scratch = try ScratchFolder(), server = try SocketServer(in: SocketFolder(scratch.url))
        defer { server.stop() }
        let helper = try HelperRun(of: "notch-hook-claude", ["--interrupted"], in: scratch, requirement: ownRequirement())
        helper.send(Data(told.utf8))
        let result = await helper.result()
        #expect(result.printed.isEmpty && result.complained.isEmpty && result.status == 0 && !result.wasKilled)
        var events = server.events.makeAsyncIterator()
        guard case .received(let connection, let message) = await events.next(), case .closed(connection.id) = await events.next() else { Issue.record("nothing was told"); return }
        #expect(String(decoding: message, as: UTF8.self) == #"{"interrupted_in":"0b5e-a_1","by":"user"}"#)
    }
}
