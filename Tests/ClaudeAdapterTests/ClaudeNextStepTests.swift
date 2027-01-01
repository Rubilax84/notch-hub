import ClaudeAdapter
import Core
import Foundation
import Testing

/// What the hook has left of the Claude app's question. The same bytes stand in its tests: `Tests/HookTests/NextStepWordTests.swift`.
struct ClaudeNextStepTests {
    private let moment = Date(timeIntervalSince1970: 7)
    private func step(_ text: String) -> NextStep? { ClaudeNotice(Data(text.utf8)).flatMap { NextStep(claude: $0, at: moment) } }

    @Test func tellsWhoAsksWhat() {
        #expect(step(#"{"asked_in":"s-1","question":"Which first?"}"#) == NextStep(session: SessionID(source: .claude, value: "s-1"), moment: moment, question: "Which first?"))
    }

    @Test func nothingIsHiddenInTheWords() {
        let read = step(#"{"asked_in":"s","question":"✅ Delete\u202e it?\nNow"}"#)
        #expect(read?.question.contains("\u{202E}") == false && read?.question.contains("\n") == false && read?.question.hasPrefix("Delete") == true)
    }

    @Test(arguments: ["", "junk", "{}", #"{"asked_in":"s"}"#, #"{"question":"a"}"#, #"{"asked_in":"s","question":"🔴"}"#, #"{"asked_in":7,"question":"a"}"#, #"{"session_id":"s","error":"rate_limit"}"#])
    func whateverElseIsNothing(text: String) { #expect(step(text) == nil) }

    @Test func neitherIsTakenForTheOther() throws {
        #expect(try TurnStop(claude: #require(ClaudeNotice(Data(#"{"asked_in":"s","question":"a"}"#.utf8)))) == nil, "nor by an app of before")
    }
}
