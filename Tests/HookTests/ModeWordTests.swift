import Foundation
@testable import notch_hook_claude
import Testing
import TestSupport
@testable import Transport

struct ModeWordTests {
    private func left(_ text: String) -> String? { ModeWord(Data(text.utf8)).map { String(decoding: $0.message, as: UTF8.self) } }
    private func told(_ event: String, _ mode: String) -> String {
        #"{"session_id":"0b5e-a_1","cwd":"/w","permission_mode":\#(mode),"hook_event_name":"\#(event)","prompt":"a secret"}"#
    }

    /// The same bytes stand in the tests of the helper for servers and of whoever reads them.
    @Test(arguments: ["UserPromptSubmit", "Stop"]) func onlyWhoseItIsAndTheModeAreLeft(event: String) throws {
        #expect(left(told(event, #""auto""#)) == #"{"worked_in":"0b5e-a_1","mode":"auto"}"#)
        #expect(left(told(event, #""acceptEdits""#).replacing(#""cwd""#, with: #""agent_id":null,"cwd""#)) == #"{"worked_in":"0b5e-a_1","mode":"acceptEdits"}"#)
        #expect(left(told(event, "\"\(String(repeating: "a", count: 40))\"")) != nil)
        #expect((try? Envelope(decoding: Data(try #require(left(told(event, #""auto""#))).utf8))) == nil, "an earlier app would make a card of it")
    }

    @Test(arguments: [#""plan""#, #""two words""#, #""a\"b""#, #""""#, "7", "null", #"{"a":"b"}"#, "\"\(String(repeating: "a", count: 41))\""])
    func planningAndWhatIsNoModeAreNotTold(mode: String) { #expect(left(told("Stop", mode)) == nil) }

    @Test(arguments: [
        "", "junk", "{}", #"{"session_id":"s","permission_mode":"auto"}"#, #"{"hook_event_name":"Stop","session_id":"s"}"#, #"{"hook_event_name":"Stop","permission_mode":"auto"}"#,
        #"{"hook_event_name":"SubagentStop","session_id":"s","permission_mode":"auto"}"#, #"{"hook_event_name":"PreToolUse","session_id":"s","permission_mode":"auto"}"#,
        #"{"hook_event_name":"Stop","session_id":"a b","permission_mode":"auto"}"#, #"{"hook_event_name":"Stop","session_id":"s","agent_id":"a1","permission_mode":"auto"}"#,
    ])
    func whateverIsNoSuchWordIsNothing(text: String) { #expect(left(text) == nil) }
}
