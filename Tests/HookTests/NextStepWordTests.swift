import Foundation
@testable import notch_hook_claude
import Testing
import TestSupport
@testable import Transport

private let told = #"{"session_id":"s-1","cwd":"/w","hook_event_name":"PostToolUse","tool_name":"mcp__ccd_turn__wrap_up","tool_input":{"ask":"Which first?","actions":[{"label":"Sliced files","line":"With time"},{"label":"Later"}],"recap":"secret","blocked":true},"tool_response":"secret"}"#

struct NextStepWordTests {
    private func left(_ text: String) -> String? { NextStepWord(Data(text.utf8)).map { String(decoding: $0.message, as: UTF8.self) } }

    /// The same bytes stand in the tests of whoever reads them.
    @Test func onlyTheQuestionIsLeft() {
        #expect(left(told) == #"{"asked_in":"s-1","question":"Which first?"}"#)
        #expect((try? Envelope(decoding: Data(left(told)!.utf8))) == nil, "an earlier app would make a card of it")
    }

    @Test func thereIsAnEndToWhatIsSent() {
        let all = left(told.replacing("Which first?", with: String(repeating: "я", count: 5000)))
        #expect(all?.count(where: { $0 == "я" }) == NextStepWord.longest)
    }

    @Test(arguments: [
        ("PostToolUse", "PreToolUse"), ("wrap_up", "update_plan"), (#""s-1""#, #""a b""#), (#""cwd""#, #""agent_id":"a1","cwd""#), (#""ask":"Which first?","#, ""), ("Which first?", ""), (#""tool_input""#, #""input""#),
    ])
    func whateverIsNoSuchQuestionIsNothing(old: String, new: String) { #expect(left(told.replacing(old, with: new)) == nil && left("junk") == nil) }
}

@Suite(.timeLimit(.minutes(1)))
struct NextStepHelperTests {
    @Test func tellsTheAppAndPrintsNothing() async throws {
        let scratch = try ScratchFolder(), server = try SocketServer(in: SocketFolder(scratch.url))
        defer { server.stop() }
        let helper = try HelperRun(of: "notch-hook-claude", ["--asked"], in: scratch, requirement: ownRequirement())
        helper.send(Data(told.utf8))
        let result = await helper.result()
        #expect(result.printed.isEmpty && result.complained.isEmpty && result.status == 0)
        var events = server.events.makeAsyncIterator()
        guard case .received(_, let message) = await events.next() else { Issue.record("nothing was told"); return }
        #expect(message == NextStepWord(Data(told.utf8))?.message)
    }
}
