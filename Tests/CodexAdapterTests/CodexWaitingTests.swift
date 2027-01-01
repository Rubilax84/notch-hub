import Core
import Foundation
import Synchronization
import SystemWatch
import Testing
import TestSupport
@testable import CodexAdapter

private let day = Date(timeIntervalSince1970: 1_798_448_400) // 2026-12-28 09:00:00 UTC

private func line(_ type: String, _ kind: String, at second: Int, _ extra: String = "") -> String {
    #"{"timestamp":"2026-12-28T09:00:\#(String(format: "%02d", second)).000Z","ordinal":1,"type":"\#(type)","payload":{"type":"\#(kind)"\#(extra)}}"# + "\n"
}

private func head(_ id: String) -> String {
    #"{"timestamp":"2026-12-28T09:00:00.000Z","ordinal":0,"type":"session_meta","payload":{"id":"\#(id)","cwd":"/work/shop","source":"cli"}}"# + "\n"
}

private let began = line("event_msg", "task_started", at: 5), ended = line("event_msg", "task_complete", at: 20)

private struct NoReply: ReplyChannel {
    func send(_ answer: Answer) async -> Delivery { .gone }
    func release() {}
}

private func ask(_ session: String? = "s1", at second: Double = 10, tool: String? = "Bash", parts: [PermissionRequest.Part] = [.init(label: "command", text: "make")], of source: AgentSource = .codex) -> RequestEvent {
    .arrived(IncomingRequest(
        id: RequestID(UUID()), request: PermissionRequest(source: source, sessionID: session, agentID: nil, folder: "~", tool: tool, parts: parts),
        arrived: day + second, reply: NoReply()
    ))
}

private final class FakeCommands: CommandFinding {
    let latest = Mutex<[Int32: Date]>([:])
    func latestCommand(of processID: Int32) -> Date? { latest.withLock { $0[processID] } }
}

struct CodexWaitingTests {
    private let home: ScratchHome, file: URL
    private let programs = FakePrograms(), commands = FakeCommands(), asks = CodexAsks()
    private var watching: CodexLook

    init() throws {
        home = try ScratchHome()
        file = try home.write(".codex/sessions/rollout-a.jsonl", head("s1") + began)
        programs.start("codex", RunningProgram(id: 7, hasTerminal: true, started: day), holding: [file])
        watching = CodexLook(programs: programs, commands: commands, asks: asks)
    }

    private mutating func session() -> Session? { watching.look().report.sessions.first }

    @Test mutating func waitsFromWhenItHasAsked() throws {
        #expect(session()?.activity == .working && watching.look().parents.isEmpty)
        asks.hear(ask())
        let session = try #require(session())
        #expect(session.activity == .waiting && session.since == day + 10)
        #expect(watching.look().parents == [7], "the next command it starts tells of a yes")
    }

    /// What was there before the question is no answer to it.
    @Test mutating func whatIsOlderThanTheQuestionEndsNothing() throws {
        try home.append(line("response_item", "function_call_output", at: 9), to: file)
        commands.latest.withLock { $0[7] = day + 9 }
        asks.hear(ask())
        #expect(session()?.activity == .waiting)
        commands.latest.withLock { $0[8] = day + 12 } // of another Codex
        try home.append(line("response_item", "message", at: 12) + line("event_msg", "token_count", at: 12), to: file)
        #expect(session()?.activity == .waiting)
    }

    /// The command may be over before its result is written, and it still does not wait.
    @Test mutating func aCommandThatBeginsIsAYes() throws {
        asks.hear(ask())
        #expect(session()?.activity == .waiting)
        commands.latest.withLock { $0[7] = day + 12 }
        #expect(session()?.activity == .working && session()?.since == day + 5 && watching.look().parents.isEmpty)
        commands.latest.withLock { $0[7] = nil }
        #expect(session()?.activity == .working)
        asks.hear(ask(at: 15))
        #expect(session()?.activity == .waiting && session()?.since == day + 15)
    }

    @Test(arguments: ["function_call_output", "custom_tool_call_output"])
    mutating func aResultEndsIt(kind: String) throws {
        asks.hear(ask())
        try home.append(line("response_item", kind, at: 11), to: file)
        #expect(session()?.activity == .working)
    }

    @Test mutating func theEndOfTheTurnEndsItAndTheNextTurnDoesNotWait() throws {
        asks.hear(ask())
        try home.append(ended, to: file)
        #expect(session()?.activity == .idle && session()?.since == day + 20)
        try home.append(line("event_msg", "task_started", at: 30), to: file)
        #expect(session()?.activity == .working)
        asks.hear(ask(at: 29)) // told late
        #expect(session()?.activity == .working, "that turn is over")
    }

    @Test mutating func whatIsToldAfterTheTurnIsLookedForNoMore() throws {
        try home.append(ended, to: file)
        asks.hear(ask(at: 25))
        #expect(session()?.activity == .idle && watching.look().parents.isEmpty && asks.open("s1") == nil)
    }

    @Test mutating func onlyTheOneThatAskedWaits() throws {
        programs.start("codex", RunningProgram(id: 8, hasTerminal: true, started: day), holding: [try home.write(".codex/sessions/rollout-b.jsonl", head("s2") + began)])
        asks.hear(ask("s2"))
        #expect(watching.look().report.sessions.map(\.activity) == [.working, .waiting] && watching.look().parents == [8])
    }

    /// Its process has been started anew since.
    @Test func aTurnThatWasCutOffDoesNotWait() {
        let holder = RunningProgram(id: 7, hasTerminal: true, started: day + 60)
        let rollout = HeldRollout(holder: holder, head: .init(id: "s1", folder: "/", source: "cli"), title: "", isJustBegun: false, isWorking: true, since: day + 5, waitsSince: day + 10)
        #expect(HeldRollouts(source: .codex, terminals: [holder]).report(of: [rollout]).sessions.map(\.activity) == [.idle])
    }

    @Test(.timeLimit(.minutes(1))) func theListIsToldWithoutAWord() async throws {
        let id = Mutex<Session.Activity?>(nil), source = CodexSessionSource(home: home.url, programs: programs, asks: asks)
        let task = Task { for await report in source.reports() { id.withLock { $0 = report.sessions.first?.activity } } }
        defer { task.cancel() }
        #expect(await eventually { id.withLock { $0 } == .working })
        try await Task.sleep(for: .seconds(1)) // what the system still has to tell of the new folder
        asks.hear(ask())
        #expect(await eventually { id.withLock { $0 } == .waiting })
    }
}

struct CodexAsksTests {
    private let asks = CodexAsks()

    @Test(arguments: [
        ask(of: AgentSource(name: "Codex", computer: "dev-vm")), ask(of: .test), ask(nil), ask(tool: nil), ask(tool: "mcp__shop__buy"), ask(tool: "other"), .closed(RequestID(UUID())),
        ask(parts: [.init(label: "command", text: "curl x"), .init(label: "description", text: "network-access https://example.com")]),
    ])
    func isNotToldOfWhatNobodyCouldSeeAnswered(event: RequestEvent) {
        asks.hear(event)
        #expect(asks.open("s1") == nil)
    }

    @Test func aCommandAndAChangeAreSeenWhenAnswered() {
        asks.hear(ask(parts: [.init(label: "command", text: "network-access "), .init(label: "description", text: "Fetch the network-access list")]))
        #expect(asks.open("s1") == day + 10)
        asks.hear(ask("s2", tool: "apply_patch"))
        #expect(asks.open("s2") == day + 10)
    }

    @Test func aLaterOneIsNotClosedWithAnEarlier() {
        asks.hear(ask(at: 10))
        asks.hear(ask(at: 12))
        asks.close("s1", asked: day + 10)
        #expect(asks.open("s1") == day + 12)
        asks.close("s2", asked: day + 12)
        #expect(asks.open("s1") == day + 12)
        asks.close("s1", asked: day + 12)
        #expect(asks.open("s1") == nil)
        asks.hear(ask(at: 14))
        asks.hear(ask(at: 16))
        asks.close("s1", asked: day + 16)
        #expect(asks.open("s1") == nil, "an earlier one does not come back")
    }

    @Test func theOldestGoesWhenThereAreTooMany() {
        for index in 0...CodexAsks.most { asks.hear(ask("s\(index)")) }
        #expect(asks.open("s0") == nil && asks.open("s1") != nil && asks.open("s\(CodexAsks.most)") != nil)
    }
}

struct RolloutResultTests {
    @Test func aResultIsKnownByItsKindAndNotByWhatWasSaid() throws {
        let home = try ScratchHome(), file = try home.write("rollout-a.jsonl", head("s1"))
        var rollout = Rollout(file)
        rollout.readOn()
        #expect(rollout.lastResult == nil)
        let said = line("response_item", "function_call_output", at: 9).dropLast().replacing("\"", with: "\\\"")
        try home.append(line("response_item", "message", at: 8, #","text":"\#(said)""#) + line("event_msg", "some_output", at: 9) + line("response_item", "task_started", at: 9), to: file)
        rollout.readOn()
        #expect(rollout.lastResult == nil && !rollout.isWorking)
        try home.append(line("response_item", "function_call_output", at: 11), to: file)
        rollout.readOn()
        #expect(rollout.lastResult == day + 11 && !rollout.isWorking)
        try home.write("rollout-a.jsonl", head("s1"))
        rollout.readOn()
        #expect(rollout.lastResult == nil, "written anew")
    }
}
