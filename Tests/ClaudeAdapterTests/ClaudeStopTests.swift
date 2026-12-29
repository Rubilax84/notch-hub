import ClaudeAdapter
import Core
import Foundation
import Testing

/// What the hooks have left of Claude's `StopFailure`. The same bytes stand in their tests: `Tests/HookTests/StopWordTests.swift` and `helper/src/stop.rs`.
struct ClaudeStopTests {
    private let moment = Date(timeIntervalSince1970: 7)

    @Test func tellsWhoseTurnItWasAndWhen() {
        let server = AgentSource(name: "Claude", computer: "dev-vm"), word = Data(#"{"session_id":"0b5e-a_1","error":"rate_limit"}"#.utf8)
        #expect(TurnStop(claude: word, at: moment) == TurnStop(session: SessionID(source: .claude, value: "0b5e-a_1"), moment: moment, cause: .tooManyRequests))
        #expect(TurnStop(claude: word, of: server, at: moment)?.session.source == server)
    }

    @Test(arguments: [
        ("rate_limit", .tooManyRequests), ("billing_error", .billing), ("account_on_hold", .billing), ("authentication_failed", .signIn), ("oauth_org_not_allowed", .signIn),
        ("cloud_credential_error", .signIn), ("server_error", .other), ("invalid_request", .other), ("model_not_found", .other), ("max_output_tokens", .other), ("unknown", .other),
        ("a_new_1", .other), ("Rate_limit", .other),
    ] as [(String, StopCause)])
    func onlyWordsOfOurListSaySomething(word: String, cause: StopCause) {
        #expect(TurnStop(claude: Data(#"{"session_id":"s","error":"\#(word)"}"#.utf8))?.cause == cause)
    }

    @Test func withoutAWordItWasStoppedAllTheSame() {
        for text in [#"{"session_id":"s"}"#, #"{"session_id":"s","error":7}"#] { #expect(TurnStop(claude: Data(text.utf8))?.cause == .other) }
    }

    @Test(arguments: ["", "junk", "{}", "[]", #"{"session_id":7}"#, #"{"session_id":"a","session_id":"b"}"#, #"{"session_id":"s","x":"# + String(repeating: "[", count: 500) + String(repeating: "]", count: 500) + "}"])
    func whateverElseIsNothing(text: String) { #expect(TurnStop(claude: Data(text.utf8)) == nil) }
}
