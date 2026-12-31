@testable import ClaudeAdapter
import Core
import Foundation
import HookRequests
import Testing
import TestSupport
import Transport

/// What the hooks have left of a mode. The same bytes stand in their tests: `Tests/HookTests/ModeWordTests.swift` and `helper/src/mode.rs`.
struct ClaudeModesTests {
    private let there = AgentSource(name: "Claude", computer: "dev-vm")
    private func id(_ value: String, _ source: AgentSource = .claude) -> SessionID { SessionID(source: source, value: value) }

    @Test(arguments: [("default", .manual), ("auto", .auto), ("acceptEdits", .acceptEdits), ("bypassPermissions", nil), ("dontAsk", nil), ("moonPhase", nil), ("plan", nil)] as [(String, WorkMode?)])
    func tellsWhoseItIsAndTheMode(word: String, mode: WorkMode?) {
        let message = Data(#"{"worked_in":"0b5e-a_1","mode":"\#(word)"}"#.utf8)
        #expect(ModeSeen(claude: message) == ModeSeen(session: id("0b5e-a_1"), mode: mode))
        #expect(ModeSeen(claude: message, of: there)?.session == id("0b5e-a_1", there))
        #expect(TurnStop(claude: message) == nil && NextStep(claude: message) == nil, "nor would an earlier hub take it for one")
    }

    @Test(arguments: ["", "junk", "{}", #"{"worked_in":"s"}"#, #"{"mode":"auto"}"#, #"{"worked_in":7,"mode":"auto"}"#, #"{"session_id":"s","error":"rate_limit"}"#])
    func whateverElseIsNothing(text: String) { #expect(ModeSeen(claude: Data(text.utf8)) == nil) }

    @Test func theLastOfEachSessionIsKept() {
        let modes = ClaudeModes()
        for (session, mode) in [(id("a"), .auto), (id("b"), .manual), (id("a", there), .acceptEdits), (id("a"), nil)] as [(SessionID, WorkMode?)] { modes.tell(ModeSeen(session: session, mode: mode)) }
        #expect(modes.last(of: id("a")) == ModeSeen(session: id("a"), mode: nil) && modes.last(of: id("b"))?.mode == .manual && modes.last(of: id("a", there))?.mode == .acceptEdits)
        #expect(modes.last(of: id("c")) == nil)
        modes.forget(there)
        #expect(modes.last(of: id("a", there)) == nil && modes.last(of: id("b"))?.mode == .manual)
    }

    @Test func noMoreAreKeptThanThereIsRoomFor() {
        let modes = ClaudeModes()
        for number in 0..<ClaudeModes.most { modes.tell(ModeSeen(session: id("\(number)"), mode: .auto)) }
        modes.tell(ModeSeen(session: id("0"), mode: .manual)) // the latest now
        #expect(modes.last(of: id("1")) != nil)
        modes.tell(ModeSeen(session: id("new"), mode: .auto))
        #expect(modes.last(of: id("1")) == nil && modes.last(of: id("0"))?.mode == .manual && modes.last(of: id("2")) != nil && modes.last(of: id("new")) != nil)
    }

    @Test func oneThatTellsOftenTakesNoRoomFromOthers() {
        let modes = ClaudeModes()
        modes.tell(ModeSeen(session: id("quiet"), mode: .manual))
        for _ in 0...ClaudeModes.most { modes.tell(ModeSeen(session: id("busy"), mode: .auto)) }
        #expect(modes.last(of: id("quiet"))?.mode == .manual)
    }

    /// The hook's word counts before the record, which is only for a session that has told nothing yet.
    @Test func theCardOfAPlanHasWhatWasToldLast() throws {
        let folder = try ScratchFolder(), modes = ClaudeModes(), record = folder.file("s.jsonl")
        try Data(#"{"type":"user","permissionMode":"auto"}"#.utf8).write(to: record)
        func before(_ source: AgentSource = .claude, _ links: Links = .ofThisMac()) -> WorkMode?? {
            let json = #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/work","transcript_path":"\#(record.path)","tool_name":"ExitPlanMode","tool_input":{"plan":"a","planFilePath":"/p.md"}}"#
            let read = ClaudeDialect(source: source, links: links, modes: modes).read(Envelope(body: Data(json.utf8), labels: ["CLAUDE_CODE_ENTRYPOINT": "cli"]))
            if case .plan(let plan) = read.request.ask { return plan.before } else { return nil }
        }
        let server = Links.ofServer(home: URL(filePath: "/home/dev"))
        modes.tell(ModeSeen(session: id("other"), mode: .manual))
        #expect(before() == .some(.auto) && before(there, server) == .some(nil))
        modes.tell(ModeSeen(session: id("s"), mode: .manual))
        #expect(before() == .some(.manual) && before(there, server) == .some(nil), "one of that id elsewhere is another")
        modes.tell(ModeSeen(session: id("s"), mode: nil))
        #expect(before() == .some(nil), "it worked in a mode that is not offered")
        modes.tell(ModeSeen(session: id("s", there), mode: .acceptEdits))
        #expect(before(there, server) == .some(.acceptEdits))
    }
}
