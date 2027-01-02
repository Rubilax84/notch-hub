@testable import ClaudeAdapter
import Core
import Foundation
import HookRequests
import Testing
import TestSupport
import Transport

/// The lines are those that Claude Code 2.1.358 was seen to write, with invented contents.
struct ModeBeforePlanTests {
    private let folder: ScratchFolder
    init() throws { folder = try ScratchFolder() }

    private func said(_ mode: String, more: String = "") -> String { #"{"type":"user","message":{"role":"user","content":"x"}\#(more),"permissionMode":"\#(mode)"}"# }
    private func turn(_ mode: String) -> String { #"{"type":"permission-mode","permissionMode":"\#(mode)","sessionId":"s"}"# }
    private func used(_ input: String) -> String { #"{"type":"assistant","message":{"content":[{"type":"tool_use","name":"x","input":\#(input)}]}}"# }

    private func read(_ lines: [String], name: String = "s.jsonl", end: String = "\n") throws -> WorkMode? {
        let file = folder.file(name)
        try Data((lines.joined(separator: "\n") + end).utf8).write(to: file)
        return ModeBeforePlan(record: file.path(percentEncoded: false)).mode
    }

    @Test func itIsTheLastThatIsNoPlanning() throws {
        #expect(try read([turn("default"), said("default"), turn("auto"), said("auto"), used("{}"), turn("plan"), said("plan")]) == .auto)
        #expect(try read([said("auto"), said("default"), said("plan")]) == .manual)
        #expect(try read([said("auto"), said("plan")], end: "") == .auto)
        #expect(try read([said("auto"), #"{"type":"user","permissionMode":"pl"#]) == .auto, "a line that is still being written")
    }

    @Test func whatIsNotOfferedOrNotThereIsUnknown() throws {
        #expect(try read([said("auto"), said("acceptEdits"), said("plan")]) == .acceptEdits)
        for mode in ["bypassPermissions", "dontAsk", "moonPhase"] { #expect(try read([said("auto"), said(mode), said("plan")]) == nil, "\(mode)") }
        #expect(try read([turn("plan"), said("plan")]) == nil && read([]) == nil)
        #expect(ModeBeforePlan(record: nil).mode == nil && ModeBeforePlan(record: folder.file("none.jsonl").path).mode == nil && ModeBeforePlan(record: "s.jsonl").mode == nil)
        #expect(try read([said("auto")], name: "s.txt") == nil)
        #expect(try read([said("auto")]) == .auto)
        try FileManager.default.createSymbolicLink(at: folder.file("link.jsonl"), withDestinationURL: folder.file("s.jsonl"))
        #expect(ModeBeforePlan(record: folder.file("link.jsonl").path).mode == nil)
    }

    /// Whatever an agent was given or a helper of it does is not how the session works.
    @Test func onlyTheTopOfALineCounts() throws {
        #expect(try read([said("default"), used(#"{"permissionMode":"auto"}"#), said("plan")]) == .manual)
        #expect(try read([said("default"), said("auto", more: #","isSidechain":true"#), said("plan")]) == .manual)
        #expect(try read([said("default"), said("auto", more: #","isSidechain":false"#), said("plan")]) == .auto)
    }

    /// The record is read in pieces from its end, and a line may lie in two of them, or in several.
    @Test(arguments: [0, 1, 40, 1_048_576 - 60, 1_048_576, 3_000_000]) func howeverMuchCameAfterIt(size: Int) throws {
        #expect(try read([said("default"), said("auto"), used("\"" + String(repeating: "a", count: size) + "\""), said("plan")]) == .auto)
        #expect(try read([said("auto", more: #","long":"\#(String(repeating: "a", count: size))""#), said("plan")]) == .auto)
    }

    @Test func tooFarBackIsUnknown() throws {
        #expect(try read([said("auto")] + (0..<17).map { _ in used("\"" + String(repeating: "a", count: 1_048_576) + "\"") } + [said("plan")]) == nil)
    }

    @Test func thePlanOnTheCardHasIt() throws {
        _ = try read([said("auto"), said("plan")])
        func before(_ links: Links) -> Plan? {
            let json = #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/work","transcript_path":"\#(folder.file("s.jsonl").path)","tool_name":"ExitPlanMode","tool_input":{"plan":"a","planFilePath":"/p.md"}}"#
            let read = ClaudeDialect(links: links).read(Envelope(body: Data(json.utf8), labels: ["CLAUDE_CODE_ENTRYPOINT": "cli"]))
            if case .plan(let plan) = read?.request.ask { return plan } else { return nil }
        }
        #expect(before(.ofThisMac())?.before == .auto)
        #expect(before(.ofServer(home: URL(filePath: "/home/dev"))) == Plan(text: "a", file: "/p.md"), "a file of that name here is none of there")
    }
}
