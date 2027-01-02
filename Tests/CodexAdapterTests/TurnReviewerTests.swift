@testable import CodexAdapter
import Core
import Foundation
import HookRequests
import Testing
import TestSupport
import Transport

/// The lines are those that Codex 0.180 was seen to write on 2027-01-02, with invented contents.
private func context(_ turn: String = "t1", _ reviewer: String? = "auto_review", type: String = "turn_context") -> String {
    let field = reviewer.map { #","approvals_reviewer":"\#($0)""# } ?? ""
    return #"{"timestamp":"2027-01-02T18:18:15.573Z","ordinal":5,"type":"\#(type)","payload":{"turn_id":"\#(turn)","root_turn_id":"\#(turn)","cwd":"/work","approval_policy":"on-request"\#(field),"permission_profile":{"type":"managed"}}}"#
}

private let call = #"{"timestamp":"2027-01-02T18:18:15.600Z","ordinal":6,"type":"response_item","payload":{"type":"function_call","arguments":"{\"type\":\"turn_context\"}"}}"#

struct TurnReviewerTests {
    private let home: ScratchHome
    init() throws { home = try ScratchHome() }

    private func isCodex(_ lines: String..., turn: String = "t1") throws -> Bool {
        let file = try home.write("rollout-a.jsonl", lines.joined(separator: "\n") + "\n")
        return TurnReviewer.isCodex(record: file.path(percentEncoded: false), turn: turn)
    }

    @Test func itIsWhenTheTurnThatAsksSaysSo() throws {
        #expect(try isCodex(context(), call))
        #expect(try isCodex(context("t0", "user"), context(), call, call))
    }

    @Test(arguments: ["user", "guardian_subagent", "AUTO_REVIEW", "auto_review ", "", nil] as [String?]) func anyOtherWordIsNot(word: String?) throws {
        #expect(try !isCodex(context("t1", word), call))
        #expect(try !isCodex(context(), context("t1", word), call), "the later one counts")
    }

    @Test func thatOfAnotherTurnSaysNothing() throws {
        #expect(try !isCodex(context("t0"), call))
        #expect(try !isCodex(context(), context("t2"), call), "a later turn has begun, and nobody knows who asks")
        #expect(try !isCodex(call) && !isCodex(""))
    }

    /// The setting for the next turn stands in a line of another kind, and what a tool was given may hold any object.
    @Test func onlyALineOfThatKindCounts() throws {
        let inner = context().replacing("\n", with: "")
        #expect(try !isCodex(context("t1", "user"), #"{"type":"event_msg","payload":{"type":"mcp_tool_call_end","arguments":\#(inner)}}"#))
        #expect(try isCodex(context(), #"{"type":"event_msg","payload":{"type":"mcp_tool_call_end","arguments":\#(context("t1", "user"))}}"#))
        #expect(try !isCodex(#"{"type":"event_msg","approvals_reviewer":"auto_review","turn_id":"t1","payload":{"x":"turn_context"}}"#))
        #expect(try !isCodex(#"{"type":"turn_context","turn_id":"t1","approvals_reviewer":"auto_review","payload":{}}"#), "not where Codex writes it")
        #expect(try !isCodex(#"{"type":"turn_context","payload":["auto_review"]}"#))
    }

    @Test func oneThatCannotBeReadMayBeTheOneThatCounts() throws {
        #expect(try !isCodex(context(), String(context("t1", "user").dropLast(3))))
        #expect(try !isCodex(context(), context("t1", #"auto_review","approvals_reviewer":"user"#)), "said twice")
    }

    @Test func aFileThatIsNoRecordSaysNothing() throws {
        #expect(try isCodex(context()))
        #expect(!TurnReviewer.isCodex(record: "rollout-a.jsonl", turn: "t1") && !TurnReviewer.isCodex(record: home.url.appending(path: "none.jsonl").path, turn: "t1"))
        try FileManager.default.createSymbolicLink(at: home.url.appending(path: "link.jsonl"), withDestinationURL: home.url.appending(path: "rollout-a.jsonl"))
        #expect(!TurnReviewer.isCodex(record: home.url.appending(path: "link.jsonl").path, turn: "t1"))
    }
}

struct ReviewedRequestTests {
    private static let command = #"{"command":"ls","sandbox_permissions":"require_escalated"}"#

    private func read(
        _ tool: String? = "Bash", event: String = "PermissionRequest", fields: String = #""transcript_path":"/r.jsonl","turn_id":"t1","#, by reviewsItself: @escaping @Sendable (String, String) -> Bool
    ) -> HookRequest? {
        let named = tool.map { #""tool_name":"\#($0)","# } ?? ""
        let json = #"{"session_id":"s",\#(fields)"cwd":"/work","hook_event_name":"\#(event)",\#(named)"tool_input":\#(Self.command)}"#
        return CodexDialect(reviewsItself: reviewsItself).read(Envelope(body: Data(json.utf8), labels: [:]))
    }

    @Test(arguments: ["Bash", "apply_patch", "network"]) func whatCodexReviewsItselfIsAskedOfNobody(tool: String) {
        #expect(read(tool) { $0 == "/r.jsonl" && $1 == "t1" } == nil)
        #expect(read(tool) { _, _ in false }?.request.tool == tool)
    }

    /// A tool of a server may have a reviewer of its own.
    @Test func whereItIsNotKnownNobodyLooks() {
        func asked(_ tool: String? = "Bash", event: String = "PermissionRequest", fields: String = #""transcript_path":"/r.jsonl","turn_id":"t1","#) -> Bool {
            read(tool, event: event, fields: fields) { _, _ in Issue.record("nobody has to look"); return true } != nil
        }
        #expect(asked("mcp__files__wipe") && asked(nil) && asked(event: "PreToolUse"))
        #expect(asked(fields: #""transcript_path":"/r.jsonl","#) && asked(fields: #""turn_id":"t1","#) && asked(fields: #""transcript_path":null,"turn_id":"t1","#))
    }

    /// The file is on the computer that asks.
    @Test func untilItIsToldHowToLookEverythingIsAsked() throws {
        let home = try ScratchHome(), file = try home.write("r.jsonl", context() + "\n")
        let json = #"{"session_id":"s","transcript_path":"\#(file.path)","turn_id":"t1","cwd":"/work","hook_event_name":"PermissionRequest","tool_name":"Bash","tool_input":\#(Self.command)}"#
        let envelope = Envelope(body: Data(json.utf8), labels: [:])
        #expect(CodexDialect().read(envelope)?.obstacle == nil && CodexDialect().read(envelope) != nil)
        #expect(CodexDialect(reviewsItself: TurnReviewer.isCodex).read(envelope) == nil)
    }
}
