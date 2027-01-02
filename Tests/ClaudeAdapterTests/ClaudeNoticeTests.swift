@testable import ClaudeAdapter
import Core
import Foundation
import HookRequests
import Testing

struct ClaudeNoticeTests {
    /// As Claude and Codex make them, and the longest that a hook passes on.
    @Test(arguments: ["0b5e6f1c-2a4d-4e8b-9c3f-7d1a5b6c8e90", "019B0C3E-7A11-7C52-B1D4-5E6F7A8B9C0D", "a_1", String(repeating: "a", count: 100)])
    func anIdAsAHookPassesItOnIsRead(id: String) {
        #expect(id.isSessionID && ClaudeNotice(Data(#"{"session_id":"\#(id)"}"#.utf8))?.session("session_id") == id)
    }

    @Test(arguments: ["", "a b", "a/b", "é", "a\u{0301}", String(repeating: "a", count: 101)]) func noOtherIs(id: String) {
        let notice = ClaudeNotice(Data(#"{"session_id":"\#(id)","asked_in":"\#(id)","worked_in":"\#(id)","question":"Which?","mode":"auto"}"#.utf8))
        #expect(!id.isSessionID && notice?.text("session_id") == id && ClaudeNotice(Data(#"{"interrupted_in":"\#(id)","by":"user"}"#.utf8)).flatMap { TurnStop(claude: $0) } == nil)
        #expect(notice.flatMap { TurnStop(claude: $0) } == nil && notice.flatMap { NextStep(claude: $0) } == nil && notice.flatMap { ModeSeen(claude: $0) } == nil)
    }

    @Test func whatIsLongerThanAnyHookSaysIsNotRead() {
        func notice(_ size: Int) -> ClaudeNotice? {
            let start = #"{"session_id":"s","x":""#, end = #""}"#
            return ClaudeNotice(Data((start + String(repeating: "a", count: size - start.utf8.count - end.utf8.count) + end).utf8))
        }
        #expect(notice(ClaudeNotice.longest) != nil && notice(ClaudeNotice.longest + 1) == nil)
        // The longest question of the hook, of signs of 25 bytes.
        #expect(ClaudeNotice(Data(#"{"asked_in":"s","question":"\#(String(repeating: "👨‍👩‍👧‍👦", count: 300))"}"#.utf8)) != nil)
    }
}
