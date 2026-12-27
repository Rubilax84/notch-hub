@testable import ClaudeAdapter
import Core
import Foundation
import Synchronization
import Testing
import Transport

private func input(
    event: String = "PermissionRequest", tool: String = "Bash", input: String = #"{"command":"ls"}"#, extra: String = "",
    client: String? = "cli", configFolder: String? = nil
) -> ClaudeHookInput {
    let json = #"{\#(extra)"hook_event_name":"\#(event)","session_id":"s","cwd":"/work","permission_mode":"default","tool_name":"\#(tool)","tool_input":\#(input)}"#
    return ClaudeHookInput(Data(json.utf8), client: client, configFolder: configFolder)
}

private func texts(_ input: ClaudeHookInput) -> [String] { input.request.parts.map { "\($0.label)=\($0.text)" } }

struct ClaudeHookInputTests {
    @Test func readsWhoAsks() {
        let plain = input()
        #expect(plain.obstacle == nil)
        #expect(plain.request == PermissionRequest(source: .claude, sessionID: "s", folder: "/work", tool: "Bash", parts: [.init(label: "command", text: "ls")]))
        let helper = input(extra: #""agent_id":"a1","prompt_id":"p","effort":{"level":"high"},"#, configFolder: "/Users/me/.claude-work")
        #expect(helper.request.agentID == "a1" && helper.request.profile == "/Users/me/.claude-work")
        #expect(helper.obstacle == nil)
    }

    /// The usual folder is the usual one also when Claude is told of it by name.
    @Test(arguments: [("/Users/me/.claude", nil), ("/Users/me/.claude-work", "work"), (nil, nil)] as [(String?, String?)])
    func namesOnlyAnUnusualProfile(folder: String?, profile: String?) {
        let json = Data(#"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/w","tool_name":"Bash","tool_input":{"command":"ls"}}"#.utf8)
        #expect(ClaudeHookInput(json, client: "cli", configFolder: folder, home: URL(filePath: "/Users/me")).request.profile == profile)
    }

    @Test func showsACommandWithAllThatGoesWithIt() {
        let command = input(input: #"{"command":"a \\\n\t&& b","description":"Says hi","dangerouslyDisableSandbox":true,"timeout":5000}"#)
        #expect(texts(command) == ["command=a \\\n\t&& b", "dangerouslyDisableSandbox=true", #"description="Says hi""#, "timeout=5000"])
        #expect(command.obstacle == nil)
    }

    @Test(arguments: [
        ("Write", #"{"file_path":"/a","content":"x\ny"}"#, ["file_path=/a", "content=x\ny"]),
        ("Write", #"{"file_path":"/a","content":""}"#, ["file_path=/a", "content="]),
        ("Edit", #"{"file_path":"/a","old_string":"x","new_string":"","replace_all":false}"#, ["file_path=/a", "old_string=x", "new_string=", "replace_all=false"]),
        ("NotebookEdit", #"{"notebook_path":"/a","new_source":"1","cell_id":"c"}"#, ["notebook_path=/a", "new_source=1", #"cell_id="c""#]),
        ("WebFetch", #"{"url":"https://a/b","n":[1,2.5,null,true,0,0.1]}"#, ["input={\n  \"n\" : [\n    1,\n    2.5,\n    null,\n    true,\n    0,\n    0.1\n  ],\n  \"url\" : \"https://a/b\"\n}"]),
        ("mcp__a__b", "{}", ["input={\n\n}"]),
    ])
    func showsTheWholeInputOfATool(tool: String, json: String, expected: [String]) {
        let request = input(tool: tool, input: json)
        #expect(texts(request) == expected)
        #expect(request.obstacle == nil)
    }

    @Test func showsWhereAToolServerComesFrom() {
        let request = input(tool: "mcp__github__push", extra: #""mcp_server":{"name":"github","source":"project"},"#)
        #expect(request.request.parts.last == .init(label: "mcp_server", text: "{\n  \"name\" : \"github\",\n  \"source\" : \"project\"\n}"))
        #expect(request.obstacle == nil)
    }

    @Test(arguments: ["AskUserQuestion", "ExitPlanMode"])
    func aQuestionIsANotice(tool: String) {
        #expect(input(tool: tool, input: #"{"plan":"x"}"#).obstacle == .needsMoreThanYesOrNo)
        #expect(input(tool: tool, input: "7", client: nil).obstacle == .needsMoreThanYesOrNo)
    }

    @Test(arguments: [
        ("Bash", "{}"), ("Bash", #"{"command":7}"#), ("Bash", #"{"command":""}"#), ("Bash", #"{"cmd":"ls"}"#),
        ("Write", #"{"file_path":"/a"}"#), ("Write", #"{"content":"a"}"#), ("Edit", #"{"file_path":"/a","old_string":"x"}"#),
        ("Read", "7"), ("Read", "null"), ("Read", #"["a"]"#),
    ])
    func anInputOfAnotherShapeIsANotice(tool: String, json: String) {
        let request = input(tool: tool, input: json)
        #expect(request.obstacle == .unreadable)
        #expect(request.request.parts.isEmpty)
        #expect(request.request.sessionID == "s" && request.request.tool == tool)
    }

    @Test(arguments: [
        "", "junk", "[]", "{",
        #"{"hook_event_name":"PreToolUse","session_id":"s","cwd":"/w","tool_name":"Bash","tool_input":{"command":"ls"}}"#,
        #"{"hook_event_name":"PreToolUse","session_id":"s","cwd":"/w","tool_name":"ExitPlanMode","tool_input":{}}"#,
        #"{"session_id":"s","cwd":"/w","tool_name":"Bash","tool_input":{"command":"ls"}}"#,
        #"{"hook_event_name":"PermissionRequest","cwd":"/w","tool_name":"Bash","tool_input":{"command":"ls"}}"#,
        #"{"hook_event_name":"PermissionRequest","session_id":"s","tool_name":"Bash","tool_input":{"command":"ls"}}"#,
        #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/w","tool_input":{"command":"ls"}}"#,
        #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/w","tool_name":"Bash"}"#,
        #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/w","tool_name":"Bash","tool_input":{"command":"\ud800"}}"#, // half of a character
        // Two names to a tool, one to Swift: it must not drop the other.
        #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/w","tool_name":"mcp__a__b","tool_input":{"\u00e9":1,"e\u0301":2}}"#,
        #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/w","tool_name":"mcp__a__b","tool_input":{"a":[{"\u00e9":1,"e\u0301":2}]}}"#,
    ])
    func whatIsNotUnderstoodIsANotice(json: String) {
        let request = ClaudeHookInput(Data(json.utf8), client: "cli", configFolder: nil)
        #expect(request.obstacle == .unreadable)
        #expect(request.request.parts.isEmpty)
    }

    @Test(arguments: [(ClaudeHookInput.textLimit - 7, nil), (ClaudeHookInput.textLimit - 6, .tooLong)] as [(Int, NoticeReason?)])
    func whatIsTooLongToReadIsANoticeWithoutAnExcerpt(length: Int, obstacle: NoticeReason?) {
        // "command" itself takes 7 bytes.
        let request = input(input: #"{"command":"\#(String(repeating: "a", count: length))"}"#)
        #expect(request.obstacle == obstacle)
        #expect(request.request.parts.isEmpty == (obstacle != nil))
    }

    @Test(arguments: [("cli", nil), ("claude-desktop", nil), ("sdk-cli", .unprovenClient), ("", .unprovenClient), (nil, .unprovenClient)] as [(String?, NoticeReason?)])
    func onlyAProvenClientGetsButtons(client: String?, obstacle: NoticeReason?) {
        #expect(input(client: client).obstacle == obstacle)
        #expect(!input(client: client).request.parts.isEmpty)
    }

    @Test func hiddenCharactersShowEverywhere() {
        let request = input(
            tool: "Ba\u{200B}sh", input: #"{"a\u202eb":"c\u200dd","e":"\u001b[2K"}"#, extra: "\"agent_id\":\"x\u{2066}\",\"mcp_server\":\"m\u{00AD}\",", configFolder: "/a\u{FEFF}"
        ).request
        #expect(request.tool == "Ba⟨U+200B⟩sh" && request.agentID == "x⟨U+2066⟩" && request.profile == "/a⟨U+FEFF⟩")
        #expect(request.parts.map(\.text) == ["{\n  \"a⟨U+202E⟩b\" : \"c⟨U+200D⟩d\",\n  \"e\" : \"\\u001b[2K\"\n}", "\"m⟨U+00AD⟩\""])
        #expect(input(input: #"{"command":"ls","x\u200b":1}"#).request.parts.last?.label == "x⟨U+200B⟩")
    }
}

struct VisibleTextTests {
    @Test(arguments: ["", "ls -la", "a\nb\tc", "Привіт, 世界 é e\u{301} 🙂 — «»"])
    func leavesPlainTextAlone(text: String) {
        #expect(text.visible == text)
    }

    @Test(arguments: [
        (0x00, "0000"), (0x08, "0008"), (0x0D, "000D"), (0x1B, "001B"), (0x7F, "007F"), (0x85, "0085"),   // control
        (0x202E, "202E"), (0x2067, "2067"), (0x200E, "200E"), (0x061C, "061C"),                          // direction
        (0x200B, "200B"), (0x2060, "2060"), (0xFEFF, "FEFF"), (0xAD, "00AD"), (0x3164, "3164"),           // nothing to see
        (0x115F, "115F"), (0x034F, "034F"), (0xFE0F, "FE0F"), (0xE0041, "E0041"), (0x2800, "2800"),
        (0xA0, "00A0"), (0x3000, "3000"), (0x2009, "2009"), (0x2028, "2028"), (0x2029, "2029"),           // other spaces and breaks
        (0xE000, "E000"), (0x0378, "0378"),                                                              // no agreed look
    ] as [(UInt32, String)])
    func spellsOutWhatIsNotSeen(value: UInt32, name: String) throws {
        let scalar = try #require(Unicode.Scalar(value))
        #expect("a\(Character(scalar))b".visible == "a⟨U+\(name)⟩b")
    }

    @Test func aReturnBeforeALineBreakShows() {
        #expect("rm -rf x\r\nls".visible == "rm -rf x⟨U+000D⟩\nls")
    }
}

struct ClaudeRequestSourceTests {
    private final class FakeConnection: Connection {
        let id = UUID()
        private let outcome: WriteOutcome
        private let state = Mutex<(written: [Data], closed: Int)>(([], 0))
        init(_ outcome: WriteOutcome = .complete) { self.outcome = outcome }
        var written: [Data] { state.withLock { $0.written } }
        var closed: Int { state.withLock { $0.closed } }
        func reply(_ payload: Data) async -> WriteOutcome {
            state.withLock { $0.written.append(payload) }
            return outcome
        }
        func close() { state.withLock { $0.closed += 1 } }
    }

    private func events(_ given: [ServerEvent]) async -> [RequestEvent] {
        let stream = AsyncStream<ServerEvent> { continuation in
            given.forEach { continuation.yield($0) }
            continuation.finish()
        }
        return await ClaudeRequestSource(connections: stream).events().reduce(into: []) { $0.append($1) }
    }

    private func message(_ labels: [String: String] = ["CLAUDE_CODE_ENTRYPOINT": "cli", "CLAUDE_CONFIG_DIR": "/c"]) throws -> Data {
        let json = #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/w","tool_name":"Bash","tool_input":{"command":"ls"}}"#
        return try Envelope(body: Data(json.utf8), labels: labels).encoded()
    }

    @Test func givesARequestTheIdOfItsConnection() async throws {
        let connection = FakeConnection()
        let events = await events([.received(connection, try message()), .closed(connection.id)])
        try #require(events.count == 2)
        guard case .arrived(let request) = events[0], case .closed(let id) = events[1] else { Issue.record("wrong events"); return }
        #expect(request.id.value == connection.id && id == request.id)
        #expect(request.obstacle == nil && request.request.profile == "/c" && request.request.sessionID == "s")
        #expect(abs(request.arrived.timeIntervalSinceNow) < 5)
        #expect(connection.closed == 0)
        request.reply.release()
        #expect(connection.closed == 1 && connection.written.isEmpty)
    }

    @Test func aMessageWithoutLabelsIsANotice() async throws {
        guard case .arrived(let request) = await events([.received(FakeConnection(), try message([:]))]).first else { Issue.record("no request"); return }
        #expect(request.obstacle == .unprovenClient && request.request.profile == nil)
    }

    @Test func hangsUpOnAMessageThatIsNotOurs() async {
        let connection = FakeConnection()
        #expect(await events([.received(connection, Data("junk".utf8))]).isEmpty)
        #expect(connection.closed == 1)
    }

    @Test(arguments: [(WriteOutcome.complete, Delivery.sent), (.partial, .uncertain), (.nothing, .gone)])
    func tellsWhatBecameOfAnAnswer(outcome: WriteOutcome, delivery: Delivery) async {
        let connection = FakeConnection(outcome)
        #expect(await ClaudeReplyChannel(connection: connection).send(.allow) == delivery)
        #expect(connection.written.count == 1)
    }

    /// Word for word what Claude Code reads: an answer in other words would be no answer.
    @Test func writesADecisionAsClaudeReadsIt() throws {
        #expect(String(decoding: ClaudeHookOutput.bytes(for: .allow), as: UTF8.self)
            == #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}"#)
        #expect(String(decoding: ClaudeHookOutput.bytes(for: .deny), as: UTF8.self)
            == #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"deny","message":"The user denied this in Notch Hub."}}}"#)
    }
}
