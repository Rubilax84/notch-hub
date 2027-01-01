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
    /// What was not to be taken for one.
    let others = Mutex<Set<String>>([])
    func latestCommand(of processID: Int32, besides names: Set<String>) -> Date? {
        others.withLock { $0 = names }
        return latest.withLock { $0[processID] }
    }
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

    /// Codex starts it as it does a command, and it may be that of another session.
    @Test mutating func ourOwnHookIsNoCommand() {
        _ = session()
        #expect(commands.others.withLock { $0 } == ["notch-hook", "notch-hook-claude"])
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
        #expect(session()?.activity == .idle && watching.look().parents.isEmpty)
        try home.append(line("event_msg", "task_started", at: 30), to: file)
        #expect(session()?.activity == .working)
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
    private let asks = CodexAsks(), one = SessionID(source: .codex, value: "s1"), dev = AgentSource(name: "Codex", computer: "dev-vm")
    private func waiting(_ session: SessionID? = nil, seesAnswers: Bool = true) -> Date? { asks.waiting(session ?? one, signs: [nil], seesAnswers: seesAnswers) }
    private func close(_ event: RequestEvent) { if case .arrived(let request) = event { asks.hear(.closed(request.id)) } }

    /// A server is lost, and with it whoever listens, in the same moment in which something is asked. Each once waited for the other, for ever. On
    /// threads of their own, so that the test itself is not held.
    @Test func whoeverStopsListeningAsSomethingIsAskedHoldsNobody() async {
        let asks = asks, event = ask(), isOver = Atomic(false)
        Thread.detachNewThread {
            for _ in 0..<4000 {
                let both = DispatchGroup(), listening = Task { for await _ in asks.news() {} }
                DispatchQueue.global().async(group: both) { asks.hear(event) }
                DispatchQueue.global().async(group: both) { listening.cancel() }
                both.wait()
            }
            isOver.store(true, ordering: .releasing)
        }
        #expect(await eventually(tries: 20_000) { isOver.load(ordering: .acquiring) })
    }

    @Test(arguments: [ask(of: .test), ask(nil), ask("a b"), .closed(RequestID(UUID()))]) func whatIsNoneOfCodexIsNotKept(event: RequestEvent) {
        asks.hear(event)
        #expect([one, SessionID(source: .test, value: "s1"), SessionID(source: .codex, value: "a b")].allSatisfy { asks.waiting($0, signs: []) == nil })
    }

    /// Whether the user has said yes to it could not be seen, so it waits only for as long as the hook does.
    @Test(arguments: [
        ask(tool: nil), ask(tool: "mcp__shop__buy"), ask(tool: "other"),
        ask(parts: [.init(label: "command", text: "curl x"), .init(label: "description", text: "network-access https://example.com")]),
    ])
    func whatNobodyCouldSeeAnsweredWaitsWithItsHook(event: RequestEvent) {
        asks.hear(event)
        #expect(waiting() == day + 10 && waiting(seesAnswers: false) == day + 10)
        asks.hear(.closed(RequestID(UUID()))) // of another
        #expect(waiting() == day + 10)
        close(event)
        #expect(waiting() == nil)
    }

    @Test(arguments: [
        ask(parts: [.init(label: "command", text: "network-access "), .init(label: "description", text: "Fetch the network-access list")]), ask(tool: "apply_patch"),
    ])
    func aCommandAndAChangeWaitOnInTheTerminal(event: RequestEvent) {
        asks.hear(event)
        close(event)
        #expect(waiting() == day + 10)
        #expect(waiting(seesAnswers: false) == nil, "a helper that does not look")
    }

    @Test func aSignEndsItAndNoneThatIsOlder() {
        asks.hear(ask(at: 10))
        #expect(asks.waiting(one, signs: [nil, day + 9, day + 10]) == day + 10)
        #expect(asks.waiting(one, signs: [nil, day + 11, day + 9]) == nil && waiting() == nil)
    }

    /// Nobody can say that it waits for as long as there is such a sign, and it goes on waiting without.
    @Test func aDoubtfulSignHidesItAndDoesNotEndIt() {
        asks.hear(ask(at: 10))
        #expect(asks.waiting(one, signs: [day + 9], doubtful: [nil, day + 11]) == nil)
        #expect(asks.waiting(one, signs: [day + 9], doubtful: [nil, day + 10]) == day + 10)
        #expect(asks.waiting(one, signs: [day + 11], doubtful: [day + 11]) == nil && waiting() == nil)
    }

    /// The clock was set back since: every sign from now on would look older than the question.
    @Test func aQuestionFromATimeToComeIsNotWaitedFor() {
        asks.hear(ask(at: 10))
        #expect(asks.waiting(one, signs: [], now: day + 10) == day + 10)
        #expect(asks.waiting(one, signs: [], now: day + 9) == nil && waiting() == nil)
    }

    @Test func onlyTheLastOfASessionCounts() {
        let first = ask(at: 10)
        asks.hear(first)
        asks.hear(ask(at: 12))
        close(first)
        #expect(waiting() == day + 12)
        #expect(asks.waiting(one, signs: [day + 13]) == nil && waiting() == nil, "the earlier one does not come back")
    }

    @Test func theSameIdOnAServerIsAnother() {
        let there = SessionID(source: dev, value: "s1")
        asks.hear(ask(at: 10, of: dev))
        #expect(waiting() == nil && waiting(there) == day + 10)
        asks.hear(ask(at: 12))
        asks.forget(dev)
        #expect(waiting(there) == nil && waiting() == day + 12)
    }

    @Test func theOldestGoesWhenThereAreTooMany() {
        for index in 0...CodexAsks.most { asks.hear(ask("s\(index)")) }
        #expect([0, 1, CodexAsks.most].map { waiting(SessionID(source: .codex, value: "s\($0)")) != nil } == [false, true, true])
    }

    @Test func eachComputerHasRoomOfItsOwn() {
        asks.hear(ask())
        for index in 0...CodexAsks.most { asks.hear(ask("s\(index)", of: dev)) }
        #expect(waiting() != nil && [0, 1].map { waiting(SessionID(source: dev, value: "s\($0)")) != nil } == [false, true])
    }

    @Test(.timeLimit(.minutes(1))) func allWhoListenAreTold() async {
        let here = asks.news(), there = asks.news(), event = ask()
        asks.hear(event)
        var first = here.makeAsyncIterator(), second = there.makeAsyncIterator()
        #expect(await first.next() != nil)
        #expect(await second.next() != nil)
        close(event)
        #expect(await first.next() != nil)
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
