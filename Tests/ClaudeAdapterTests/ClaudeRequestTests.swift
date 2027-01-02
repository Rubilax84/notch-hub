@testable import ClaudeAdapter
import Core
import Foundation
@testable import HookRequests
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

    @Test(arguments: [
        ("/Users/me/work/shop", "~/work/shop"), ("/Users/me", "~"), ("/Users/me/", "~/"), ("/Users/meg/shop", "/Users/meg/shop"), ("/srv/shop", "/srv/shop"),
        ("/srv/a\\u202eb\\nc", "/srv/a⟨U+202E⟩b⟨U+000A⟩c"), ("shop", nil), ("~/shop", nil), ("", nil),
    ] as [(String, String?)], ["/Users/me", "/Users/me/"])
    func tellsInWhichFolderItRuns(folder: (given: String, shown: String?), home: String) {
        let json = Data(#"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"\#(folder.given)","tool_name":"Bash","tool_input":{"command":"ls"}}"#.utf8)
        let input = ClaudeHookInput(json, client: "cli", configFolder: nil, home: URL(filePath: home))
        #expect(input.request.folder == folder.shown)
        #expect(input.obstacle == (folder.shown == nil ? .unreadable : nil), "without it nobody knows what the command does")
    }

    @Test func aNameTooLongToReadIsANoticeToo() {
        #expect(input(tool: String(repeating: "t", count: HookRequest.textLimit), input: "{}").obstacle == .tooLong)
        let json = Data(#"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/\#(String(repeating: "f", count: HookRequest.textLimit))","tool_name":"Bash","tool_input":{"command":"ls"}}"#.utf8)
        #expect(ClaudeHookInput(json, client: "cli", configFolder: nil).obstacle == .tooLong)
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
        // One more or less is another account.
        ("mcp__a__b", #"{"a":9007199254740993}"#, ["input={\n  \"a\" : 9007199254740993\n}"]),
        ("mcp__a__b", #"{"a":-9007199254740993}"#, ["input={\n  \"a\" : -9007199254740993\n}"]),
        ("mcp__a__b", #"{"a":9223372036854775807}"#, ["input={\n  \"a\" : 9223372036854775807\n}"]),
        ("mcp__a__b", #"{"a":18446744073709551615}"#, ["input={\n  \"a\" : 18446744073709551615\n}"]),
        ("mcp__a__b", #"{"a":9007199254740992}"#, ["input={\n  \"a\" : 9007199254740992\n}"]),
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
        // The same name twice: the first counts here, the last in Claude.
        #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/w","tool_name":"Bash","tool_input":{"command":"ls","command":"rm -rf ~"}}"#,
        #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/w","tool_name":"Bash","tool_input":{"command":"ls","\u0063ommand":"rm -rf ~"}}"#,
        #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/w","tool_name":"Bash","tool_input":{"command":"ls"},"tool_input":{"command":"rm -rf ~"}}"#,
        #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/w","tool_name":"Read","tool_name":"Bash","tool_input":{"command":"ls"}}"#,
        #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/w","cwd":"/x","tool_name":"Bash","tool_input":{"command":"ls"}}"#,
        #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/w","tool_name":"mcp__a__b","tool_input":{"a":[1,{"b":{"c":1,"d":":","c":2}}]}}"#,
    ])
    func whatIsNotUnderstoodIsANotice(json: String) {
        let request = ClaudeHookInput(Data(json.utf8), client: "cli", configFolder: nil)
        #expect(request.obstacle == .unreadable)
        #expect(request.request.parts.isEmpty)
    }

    /// On the small stack of a shared thread some 170 levels ended the whole app.
    @Test(arguments: [(JSONOutline.deepest - 2, true), (JSONOutline.deepest - 1, false), (300, false), (511, false), (100_000, false)], ["list", "object"])
    func whatIsNestedTooDeepIsANotice(levels: (count: Int, isRead: Bool), kind: String) async {
        let opening = kind == "list" ? "[" : #"{"b":"#, closing = kind == "list" ? "]" : "}"
        let deep = String(repeating: opening, count: levels.count) + "1" + String(repeating: closing, count: levels.count)
        let json = #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/w","tool_name":"mcp__a__b","tool_input":{"a":\#(deep)}}"#
        let request = await Task.detached { ClaudeHookInput(Data(json.utf8), client: "cli", configFolder: nil) }.value
        #expect(request.obstacle == (levels.isRead ? nil : .unreadable) && request.request.parts.isEmpty == !levels.isRead)
    }

    /// Many beside each other are no depth, and neither are brackets in a text.
    @Test func bracketsBesideEachOtherOrInATextAreNoDepth() {
        let beside = Array(repeating: "[{}]", count: 200).joined(separator: ","), text = String(repeating: #"[{\""#, count: 200)
        #expect(input(input: #"{"command":"\#(text)","n":[\#(beside)]}"#).obstacle == nil)
    }

    /// Only the names count, not what looks like them inside a text.
    @Test func colonsAndQuotesInATextAreNoNames() {
        let request = input(input: #"{"command":"echo \"a\": \\\"b\\\\\":\", \"command\":1","n":{"command":"x:y"},"m":[{"command":1},{"command":2},{}]}"#)
        #expect(request.obstacle == nil)
        #expect(request.request.parts.first?.text == #"echo "a": \"b\\":", "command":1"#)
    }

    @Test(arguments: [String.Encoding.utf16, .utf16LittleEndian, .utf32BigEndian])
    func anotherEncodingIsANotice(encoding: String.Encoding) throws {
        let json = #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/w","tool_name":"Bash","tool_input":{"command":"ls"}}"#
        #expect(ClaudeHookInput(try #require(json.data(using: encoding)), client: "cli", configFolder: nil).obstacle == .unreadable)
    }

    @Test(arguments: [(HookRequest.textLimit - 16, nil), (HookRequest.textLimit - 15, .tooLong)] as [(Int, NoticeReason?)])
    func whatIsTooLongToReadIsANoticeWithoutAnExcerpt(length: Int, obstacle: NoticeReason?) {
        // "command", "Bash" and "/work" take 16 bytes themselves.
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

    /// Another agent, which cannot wait for long.
    private struct Slow: HookDialect {
        let agent: String? = "slow", patience: Duration? = .seconds(3)
        func read(_ envelope: Envelope) -> HookRequest? {
            if envelope.labels["ASKS"] == "nobody" { return nil }
            return HookRequest(PermissionRequest(source: AgentSource(name: "Slow"), sessionID: nil, folder: nil, tool: nil, parts: []), obstacle: nil)
        }
    }

    @Test func eachAgentIsReadInItsOwnWay() async throws {
        let stranger = FakeConnection()
        let events = await events([
            .received(FakeConnection(), try message()), .received(FakeConnection(), try message(["NOTCH_AGENT": "slow"])), .received(stranger, try message(["NOTCH_AGENT": "other"])),
        ])
        let requests = events.compactMap { if case .arrived(let request) = $0 { request } else { nil } }
        #expect(requests.map(\.request.source.name) == ["Claude", "Slow"] && requests.map(\.patience) == [nil, .seconds(3)])
        #expect(stranger.closed == 1)
    }

    /// The hook ends without a word, and the agent goes on as without the hub.
    @Test func whereNobodyIsToBeAskedTheHookIsLetGo() async throws {
        let silent = FakeConnection(), other = FakeConnection()
        let events = await events([.received(silent, try message(["NOTCH_AGENT": "slow", "ASKS": "nobody"])), .received(other, try message(["NOTCH_AGENT": "slow"]))]) { _ in Issue.record("it is no notice") }
        #expect(events.count == 1 && silent.closed == 1 && silent.written.isEmpty && other.closed == 0)
    }

    /// The hook says how long it waits; the hub is to be done a little sooner. What no hook of ours says counts as nothing said.
    @Test(arguments: [
        (nil, nil, nil), ("670", nil, 660), ("60", nil, 50), ("3600", nil, 3590), ("59", nil, nil), ("3601", nil, nil), ("-670", nil, nil), ("soon", nil, nil), ("", nil, nil),
        (nil, "slow", 3), ("670", "slow", 660), ("soon", "slow", 3),
    ] as [(String?, String?, Int?)])
    func aCardGoesByWhatItsHookSaysOfItself(told: String?, agent: String?, seconds: Int?) async throws {
        var labels = ["CLAUDE_CODE_ENTRYPOINT": "cli"]
        (labels["NOTCH_PATIENCE"], labels["NOTCH_AGENT"]) = (told, agent)
        guard case .arrived(let request) = await events([.received(FakeConnection(), try message(labels))]).first else { Issue.record("no request"); return }
        #expect(request.patience == seconds.map { .seconds($0) })
    }

    private func events(_ given: [ServerEvent], hear: @escaping @Sendable (Data) -> Void = { _ in }) async -> [RequestEvent] {
        let stream = AsyncStream<ServerEvent> { continuation in
            given.forEach { continuation.yield($0) }
            continuation.finish()
        }
        return await HookRequestSource(connections: stream, dialects: [ClaudeDialect(), Slow()], hear: hear).events().reduce(into: []) { $0.append($1) }
    }

    private func message(_ labels: [String: String] = ["CLAUDE_CODE_ENTRYPOINT": "cli", "CLAUDE_CONFIG_DIR": "/c"]) throws -> Data {
        let json = #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/w","tool_name":"Bash","tool_input":{"command":"ls"}}"#
        return try Envelope(body: Data(json.utf8), labels: labels).encoded()
    }

    /// Lists in lists ended the whole app, from any program of the user: some 250 levels as text, and as a binary list also one that holds itself.
    @Test func onlyWhatAHookOfOursSendsIsOpened() async throws {
        let whole = try message()
        #expect(SmallList.isOne(whole))
        var labels = Dictionary(uniqueKeysWithValues: (0..<30).map { ("name \($0)", "value \($0)") })
        #expect(SmallList.isOne(try message(labels)) == false)
        labels = labels.filter { $0.key.hasSuffix("1") }
        #expect(SmallList.isOne(try message(labels)))
        let deep = "<plist version=\"1.0\">" + String(repeating: "<array>", count: 5000) + String(repeating: "</array>", count: 5000) + "</plist>"
        // An array whose one member is itself.
        let trailer: [UInt8] = [0, 0, 0, 0, 0, 0, 1, 1] + [0, 0, 0, 0, 0, 0, 0, 1] + [UInt8](repeating: 0, count: 8) + [0, 0, 0, 0, 0, 0, 0, 10]
        let itself = Data(Array("bplist00".utf8) + [0xA1, 0x00, 0x08] + trailer)
        var many = whole
        many[many.count - 24] = 1 // a number of objects that nobody has
        let wrong: [Data] = [Data(deep.utf8), itself, many, Data(whole.prefix(39)), Data("bplist00".utf8), Data()]
        for message in wrong + [Data(deep.utf8) + Data(count: 32)] where message != itself { #expect(!SmallList.isOne(message)) }
        for message in wrong {
            let connection = FakeConnection()
            #expect(await events([.received(connection, message)]).isEmpty && connection.closed == 1)
        }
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

    /// A hub that listens for no such word, as every earlier one, makes no card of it: see the test above, by the default of `hear`.
    @Test func whatIsNoRequestIsHeardAndLetGo() async throws {
        let connection = FakeConnection(), other = FakeConnection(), heard = Mutex<[Data]>([]), word = Data(#"{"session_id":"s","error":"rate_limit"}"#.utf8)
        let events = await events([.received(connection, word), .received(other, try message(["NOTCH_AGENT": "nobody"]))]) { data in heard.withLock { $0.append(data) } }
        #expect(events.isEmpty && connection.closed == 1 && connection.written.isEmpty && other.closed == 1)
        #expect(heard.withLock { $0 } == [word], "a request of an agent nobody knows is none of it")
    }

    @Test(arguments: [(WriteOutcome.complete, Delivery.sent), (.partial, .uncertain), (.nothing, .gone)])
    func tellsWhatBecameOfAnAnswer(outcome: WriteOutcome, delivery: Delivery) async {
        let connection = FakeConnection(outcome)
        #expect(await HookReplyChannel(connection: connection, wording: YesOrNo()).send(.allow) == delivery)
        #expect(connection.written.count == 1)
    }

    /// Nothing is written, and Claude asks by itself.
    @Test func anAnswerWithoutWordsLetsTheHookGo() async {
        let connection = FakeConnection()
        #expect(await HookReplyChannel(connection: connection, wording: YesOrNo()).send(.approvePlan(.manual)) == .gone)
        #expect(connection.written.isEmpty && connection.closed == 1)
    }

    /// Word for word what Claude Code reads: an answer in other words would be no answer.
    @Test func writesADecisionAsClaudeReadsIt() throws {
        #expect(YesOrNo().bytes(for: .allow).map { String(decoding: $0, as: UTF8.self) }
            == #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}"#)
        #expect(YesOrNo().bytes(for: .deny).map { String(decoding: $0, as: UTF8.self) }
            == #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"deny","message":"The user denied this in Notch Hub."}}}"#)
    }
}
