import ClaudeAdapter
import Core
import Foundation
import Testing

/// What the hooks have left of Claude's `StopFailure`. The same bytes stand in their tests: `Tests/HookTests/StopWordTests.swift` and `helper/src/stop.rs`.
struct ClaudeStopTests {
    private func stop(_ text: String, of source: AgentSource = .claude, at moment: Date = .now) -> TurnStop? { ClaudeNotice(Data(text.utf8)).flatMap { TurnStop(claude: $0, of: source, at: moment) } }
    private let moment = Date(timeIntervalSince1970: 7)

    @Test func tellsWhoseTurnItWasAndWhen() {
        let server = AgentSource(name: "Claude", computer: "dev-vm"), word = #"{"session_id":"0b5e-a_1","error":"rate_limit"}"#
        #expect(stop(word, at: moment) == TurnStop(session: SessionID(source: .claude, value: "0b5e-a_1"), moment: moment, cause: .tooManyRequests))
        #expect(stop(word, of: server, at: moment)?.session.source == server)
    }

    @Test(arguments: [
        ("rate_limit", .tooManyRequests), ("billing_error", .billing), ("account_on_hold", .billing), ("authentication_failed", .signIn), ("oauth_org_not_allowed", .signIn),
        ("cloud_credential_error", .signIn), ("server_error", .other), ("invalid_request", .other), ("model_not_found", .other), ("max_output_tokens", .other), ("unknown", .other),
        ("a_new_1", .other), ("Rate_limit", .other),
    ] as [(String, StopCause)])
    func onlyWordsOfOurListSaySomething(word: String, cause: StopCause) {
        #expect(stop(#"{"session_id":"s","error":"\#(word)"}"#)?.cause == cause)
    }

    @Test func withoutAWordItWasStoppedAllTheSame() {
        for text in [#"{"session_id":"s"}"#, #"{"session_id":"s","error":7}"#] { #expect(stop(text)?.cause == .other) }
    }

    /// The same bytes stand in `Tests/HookTests/InterruptWordTests.swift` and `helper/src/interrupt.rs`.
    @Test(arguments: [(#","by":"user""#, true), (#","by":"other""#, false), (#","by":"a_new_1""#, false), (#","by":7"#, false), ("", false)])
    func oneThatWasBrokenOffSaysWhetherTheUserDidIt(by: String, isByUser: Bool) {
        let server = AgentSource(name: "Claude", computer: "dev-vm"), id = SessionID(source: server, value: "0b5e-a_1")
        #expect(stop(#"{"interrupted_in":"0b5e-a_1"\#(by)}"#, of: server, at: moment) == TurnStop(session: id, moment: moment, cause: .interrupted, isByUser: isByUser))
    }

    @Test(arguments: ["", "junk", "{}", "[]", #"{"session_id":7}"#, #"{"interrupted_in":7,"by":"user"}"#, #"{"by":"user"}"#, #"{"session_id":"a","session_id":"b"}"#, #"{"session_id":"s","x":"# + String(repeating: "[", count: 500) + String(repeating: "]", count: 500) + "}"])
    func whateverElseIsNothing(text: String) { #expect(stop(text) == nil) }
}
