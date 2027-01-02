@testable import CodexAdapter
import Core
import Foundation
@testable import HookRequests
import Testing
import Transport

/// The inputs are those that Codex 0.180 was seen to hand to a hook on 2026-12-28, with invented contents.
struct CodexRequestTests {
    private func read(_ tool: String, _ input: String, more: String = "", event: String = "PermissionRequest") -> HookRequest {
        let json = #"""
            {"session_id":"s","turn_id":"t","transcript_path":"/x.jsonl","cwd":"/Users/me/shop","hook_event_name":"\#(event)","model":"m","permission_mode":"default","tool_name":"\#(tool)","tool_input":\#(input)\#(more)}
            """#
        return CodexHookInput(Data(json.utf8), home: URL(filePath: "/Users/me")).read
    }
    private func texts(_ read: HookRequest) -> [String] { read.request.parts.map { "\($0.label): \($0.text)" } }

    @Test func aCommandOutsideTheSandboxCanBeAnswered() {
        let read = read("Bash", #"{"command":"git push","description":"May I?","sandbox_permissions":"require_escalated"}"#)
        #expect(read.obstacle == nil && texts(read) == ["command: git push", "sandbox: Runs outside Codex’s sandbox", "description: May I?"])
        #expect(read.request.source == .codex && read.request.sessionID == "s" && read.request.folder == "~/shop" && read.request.tool == "Bash" && read.request.agentID == nil)
        #expect(self.read("Bash", #"{"command":"ls","sandbox_permissions":"require_escalated"}"#, more: #","agent_id":"helper""#).request.agentID == "helper")
    }

    /// Rights that only Codex’s own dialog names: the network, a folder to write to.
    @Test(arguments: [#"{"command":"touch x","description":"j"}"#, #"{"command":"touch x","sandbox_permissions":"with_additional_permissions"}"#, #"{"command":"touch x","sandbox_permissions":true}"#])
    func aCommandWithRightsThatAreNotToldCannot(input: String) {
        let read = read("Bash", input)
        #expect(read.obstacle == .notAllTold && texts(read).first == "command: touch x")
    }

    @Test func whatIsNewInARequestIsShown() {
        let read = read("Bash", #"{"command":"ls","sandbox_permissions":"require_escalated","more":{"network":true}}"#)
        #expect(read.obstacle == nil && texts(read).last == "more: {\n  \"network\" : true\n}")
    }

    /// `NOTES.md` in a repository may be a link to a file that the shell runs.
    @Test func aPatchTellsWhichOfItsFilesLeadElsewhere() throws {
        let links = Links(home: URL(filePath: "/Users/me")) { ["/Users/me/shop/NOTES.md": "../.zshrc", "/Users/me/shop/out": "/srv"][$0] }
        func ends(_ lines: String...) throws -> [String] {
            let patch = (["*** Begin Patch"] + lines + ["*** End Patch"]).joined(separator: "\\n")
            let json = #"{"session_id":"s","cwd":"/Users/me/shop","hook_event_name":"PermissionRequest","tool_name":"apply_patch","tool_input":{"command":"\#(patch)"}}"#
            let read = try #require(CodexDialect(home: URL(filePath: "/Users/me"), links: links).read(Envelope(body: Data(json.utf8), labels: [:])))
            #expect(read.obstacle == nil && read.request.parts.first?.label == "changes")
            return read.request.parts.dropFirst().map { "\($0.label): \($0.text)" }
        }
        #expect(try ends("*** Add File: a.md", "+x").isEmpty)
        #expect(try ends("*** Update File: NOTES.md", "+x") == ["leads to: NOTES.md → ~/.zshrc"])
        #expect(try ends("*** Update File: a.md", "*** Move to: out/a.md", "+x", "*** Delete File:  NOTES.md", "*** Add File: out/a.md") == ["leads to: out/a.md → /srv/a.md\nNOTES.md → ~/.zshrc"])
        let long = CodexDialect(links: Links(home: URL(filePath: "/h")) { _ in Issue.record("nobody has to look"); return nil })
        let many = String(repeating: "*** Add File: a\\n", count: HookRequest.textLimit / 16 + 1)
        let json = #"{"session_id":"s","cwd":"/w","hook_event_name":"PermissionRequest","tool_name":"apply_patch","tool_input":{"command":"\#(many)"}}"#
        #expect(long.read(Envelope(body: Data(json.utf8), labels: [:]))?.obstacle == .tooLong)
        #expect(try ends("+*** Add File: NOTES.md").isEmpty, "a line that is written, not a file")
    }

    @Test func changesToFilesAndToolsOfServersCanBeAnswered() {
        let patch = read("apply_patch", #"{"command":"*** Begin Patch\n*** Add File: /a\n+hi\n*** End Patch"}"#)
        #expect(patch.obstacle == nil && texts(patch) == ["changes: *** Begin Patch\n*** Add File: /a\n+hi\n*** End Patch"])
        let server = read("mcp__files__wipe", #"{"path":"/a"}"#)
        #expect(server.obstacle == nil && texts(server) == ["input: {\n  \"path\" : \"/a\"\n}"] && server.request.tool == "mcp__files__wipe")
    }

    @Test func aToolThatIsNotKnownCannot() {
        #expect(read("network", #"{"host":"example.com"}"#).obstacle == .notAllTold)
    }

    @Test func whatCannotBeMadeOutIsUnreadable() {
        let good = #"{"command":"ls","sandbox_permissions":"require_escalated"}"#
        #expect(read("Bash", good, event: "PreToolUse").obstacle == .unreadable)
        for input in ["{}", #"{"command":""}"#, #"{"command":["ls"],"sandbox_permissions":"require_escalated"}"#, "[]", "7"] {
            #expect(read("Bash", input).obstacle == .unreadable)
        }
        #expect(read("apply_patch", #"{"patch":"x"}"#).obstacle == .unreadable)
        #expect(CodexHookInput(Data("junk".utf8)).read.obstacle == .unreadable)
        for field in ["session_id", "cwd", "tool_name"] {
            var fields: [String: Any] = ["session_id": "s", "cwd": "/w", "tool_name": "Bash", "hook_event_name": "PermissionRequest", "tool_input": ["command": "ls", "sandbox_permissions": "require_escalated"]]
            #expect(CodexHookInput(try! JSONSerialization.data(withJSONObject: fields)).read.obstacle == nil)
            fields[field] = nil
            #expect(CodexHookInput(try! JSONSerialization.data(withJSONObject: fields)).read.obstacle == .unreadable)
        }
    }

    @Test func aVeryLongOneCannot() {
        let long = String(repeating: "x", count: HookRequest.textLimit)
        let read = read("apply_patch", #"{"command":"\#(long)"}"#)
        #expect(read.obstacle == .tooLong && read.request.parts.isEmpty)
        #expect(self.read("Bash", #"{"command":"\#(long)"}"#).obstacle == .tooLong)
    }

    /// Why it cannot be answered is said, not how long it is.
    @Test func whatCannotBeMadeOutIsNotCalledLong() {
        let request = PermissionRequest(source: .codex, sessionID: nil, folder: nil, tool: String(repeating: "t", count: HookRequest.textLimit + 1), parts: [])
        for reason in [NoticeReason.unreadable, .needsMoreThanYesOrNo] { #expect(HookRequest(request, obstacle: reason).obstacle == reason) }
        #expect(HookRequest(request, obstacle: .notAllTold).obstacle == .tooLong && HookRequest(request, obstacle: nil).obstacle == .tooLong)
    }

    @Test func whatCannotBeSeenIsMadeVisible() {
        #expect(!texts(read("Bash", #"{"command":"ls \u202e x","sandbox_permissions":"require_escalated"}"#))[0].contains("\u{202E}"))
    }

    @Test func codexIsNotKeptWaitingForLong() throws {
        let dialect = CodexDialect()
        #expect(dialect.agent == "codex" && dialect.patience == .seconds(20))
        let read = try #require(dialect.read(Envelope(body: Data("{}".utf8), labels: [:]))), wording = read.wording
        #expect(read.obstacle == .unreadable)
        #expect(wording.bytes(for: .approvePlan(.manual)) == nil && wording.bytes(for: .keepPlanning) == nil, "it knows a yes and a no")
        #expect(wording.bytes(for: .allow).map { String(decoding: $0, as: UTF8.self) } == #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}"#)
    }

    @Test func readsARequestAsOneOfItsComputer() throws {
        let body = Data(#"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/home/dev/shop","tool_name":"Bash","tool_input":{"command":"ls","sandbox_permissions":"require_escalated"}}"#.utf8)
        let server = AgentSource(name: "Codex", computer: "dev-vm"), dialect = CodexDialect(source: server, home: URL(filePath: "/home/dev", directoryHint: .isDirectory))
        let there = try #require(dialect.read(Envelope(body: body, labels: ["NOTCH_AGENT": "codex"]))), here = try #require(CodexDialect().read(Envelope(body: body, labels: [:])))
        #expect(there.obstacle == nil && there.request.source == server && there.request.folder == "~/shop")
        #expect(here.request.source == .codex && here.request.folder == "/home/dev/shop")
        #expect(dialect.agent == "codex" && dialect.patience == .seconds(20))
    }
}
