@testable import AgentsFeature
import AppKit
import ClaudeAdapter
@testable import CodexAdapter
import Core
import Foundation
@testable import NotchHub
import Testing
import TestSupport
import Transport

/// Stands in for the centre of the whole Mac: what is posted here stays here. What only that one can do goes on to it, since AppKit needs it too.
private final class OwnCentre: NotificationCenter, @unchecked Sendable {
    private let whole = DistributedNotificationCenter.default()
    override func forwardingTarget(for selector: Selector!) -> Any? { whole }
}

private struct StreamedSource: SessionSource {
    let source: AgentSource
    let stream: AsyncStream<SourceReport>
    func reports() -> AsyncStream<SourceReport> { stream }
}

/// The whole way: Claude's JSON into the built helper, through the socket to the broker, and the decision back out.
/// One after the other, since a sign such as sleep reaches every engine in the process.
@Suite(.serialized, .timeLimit(.minutes(1)))
@MainActor
struct RequestEngineTests {
    private let scratch: ScratchFolder
    private let engine = RequestEngine()

    init() throws {
        scratch = try ScratchFolder()
        for need in [AnsweringGate.Need.wanted, .drawn, .shown] { engine.gate.set(need, true) }
    }

    private func ask(tool: String = "Bash", session: String = "s", command: String = "touch a", input: String? = nil) throws -> HelperRun {
        let helper = try HelperRun(in: scratch, requirement: ownRequirement(), environment: ["CLAUDE_CODE_ENTRYPOINT": "cli"])
        helper.send(Data("""
            {"hook_event_name":"PermissionRequest","session_id":"\(session)","cwd":"/tmp","tool_name":"\(tool)","tool_input":\(input ?? #"{"command":"\#(command)"}"#)}
            """.utf8))
        return helper
    }

    /// The gate opens a moment after it was told to; whoever asks sooner is sent back.
    private func start() async throws {
        try engine.start(in: SocketFolder(scratch.url))
        #expect(await eventually { await engine.broker.isAccepting })
    }

    private func cards(until condition: ([RequestCard]) -> Bool) async -> [RequestCard] {
        for await cards in await engine.broker.snapshots() where condition(cards) { return cards }
        return []
    }

    /// Also while nobody answers here: the list tells that it waits.
    @Test(arguments: [true, false]) func whatCodexAsksIsKnownToTheList(isAnswering: Bool) async throws {
        try await start()
        engine.gate.set(.wanted, isAnswering)
        let helper = try HelperRun(["--agent", "codex"], in: scratch, requirement: ownRequirement())
        helper.send(Data(#"{"hook_event_name":"PermissionRequest","session_id":"c","cwd":"/tmp","tool_name":"Bash","tool_input":{"command":"make"}}"#.utf8))
        #expect(await eventually { engine.asks.waiting(SessionID(source: .codex, value: "c"), signs: []) != nil })
        helper.process.terminate()
        engine.stop()
    }

    /// "Approve for me": the hook ends at once without a word, and Codex goes on to its reviewer. Nobody is waited for meanwhile.
    @Test func whatCodexReviewsItselfMakesNoCard() async throws {
        try await start()
        defer { engine.stop() }
        func ask(_ reviewer: String) throws -> HelperRun {
            let record = scratch.file("rollout-\(reviewer).jsonl")
            try Data((#"{"type":"turn_context","payload":{"turn_id":"t","approvals_reviewer":"\#(reviewer)"}}"# + "\n").utf8).write(to: record)
            let helper = try HelperRun(["--agent", "codex"], in: scratch, requirement: ownRequirement())
            helper.send(Data(#"{"hook_event_name":"PermissionRequest","session_id":"c","turn_id":"t","transcript_path":"\#(record.path)","cwd":"/tmp","tool_name":"Bash","tool_input":{"command":"make","sandbox_permissions":"require_escalated"}}"#.utf8))
            return helper
        }
        let result = try await ask("auto_review").result()
        #expect(result.printed.isEmpty && result.complained.isEmpty && result.status == 0)
        #expect(await cards { _ in true }.isEmpty && engine.asks.waiting(SessionID(source: .codex, value: "c"), signs: []) == nil)
        let asking = try ask("user"), card = try #require(await cards { !$0.isEmpty }.first)
        #expect(await engine.broker.decide(card.id, .deny) == .sent)
        #expect(await asking.result().printed.contains(Data("deny".utf8)))
    }

    @Test(arguments: [
        (Answer.allow, #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}"#),
        (.deny, #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"deny","message":"The user denied this in Notch Hub."}}}"#),
    ])
    func carriesADecisionBack(answer: Answer, printed: String) async throws {
        try await start()
        defer { engine.stop() }
        let helper = try ask()
        let card = try #require(await cards { !$0.isEmpty }.first)
        #expect(card.request.parts == [.init(label: "command", text: "touch a")])
        #expect(await engine.broker.decide(card.id, answer) == .sent)
        let result = await helper.result()
        #expect(String(decoding: result.printed, as: UTF8.self) == printed)
        #expect(result.complained.isEmpty && result.status == 0)
    }

    @Test func carriesAChoiceAndAWordToAPlanBack() async throws {
        try await start()
        defer { engine.stop() }
        let asking = try ask(tool: "AskUserQuestion", input: #"{"questions":[{"question":"Which?","header":"h","options":[{"label":"a","description":""},{"label":"b","description":""}],"multiSelect":false}]}"#)
        let question = try #require(await cards { !$0.isEmpty }.first)
        guard case .questions(let questions) = question.request.ask else { Issue.record("no question"); return }
        #expect(await engine.broker.decide(question.id, .chosen(try #require(Choices([[1]], of: questions)))) == .sent)
        #expect(await String(decoding: asking.result().printed, as: UTF8.self)
            == #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow","updatedInput":{"answers":{"Which?":"b"},"questions":[{"header":"h","multiSelect":false,"options":[{"description":"","label":"a"},{"description":"","label":"b"}],"question":"Which?"}]}}}}"#)

        let planning = try ask(tool: "ExitPlanMode", input: #"{"plan":"1. a","planFilePath":"/p.md"}"#)
        let plan = try #require(await cards { !$0.isEmpty }.first)
        #expect(await engine.broker.decide(plan.id, .keepPlanning) == .sent)
        #expect(await planning.result().printed.contains(Data("keep planning".utf8)))
    }

    @Test func twoIdenticalRequestsAtOnceGetTheirOwnAnswers() async throws {
        try await start()
        defer { engine.stop() }
        let first = try ask()
        let a = try #require(await cards { $0.count == 1 }.first)
        let second = try ask()
        let b = try #require(await cards { $0.count == 2 }.last)
        #expect(await engine.broker.decide(a.id, .deny) == .sent)
        #expect(await engine.broker.decide(b.id, .allow) == .sent)
        #expect(await first.result().printed.contains(Data("deny".utf8)))
        #expect(await second.result().printed.contains(Data("allow".utf8)))
    }

    /// It makes no card, and comes through with the gate shut as well: nothing is asked.
    @Test(arguments: [true, false]) func aTurnThatWasStoppedIsToldOf(isOpen: Bool) async throws {
        engine.gate.set(.wanted, isOpen)
        try engine.start(in: SocketFolder(scratch.url))
        defer { engine.stop() }
        var stops = engine.stops.stream().makeAsyncIterator()
        let helper = try HelperRun(of: "notch-hook-claude", ["--stopped"], in: scratch, requirement: ownRequirement())
        helper.send(Data(#"{"hook_event_name":"StopFailure","session_id":"s","error":"authentication_failed","last_assistant_message":"x"}"#.utf8))
        let stop = await stops.next(), result = await helper.result()
        #expect(stop?.session == SessionID(source: .claude, value: "s") && stop?.cause == .signIn && abs(stop?.moment.timeIntervalSinceNow ?? 99) < 30)
        #expect(result.printed.isEmpty && result.complained.isEmpty && result.status == 0)
        #expect(await cards { _ in true }.isEmpty)
    }

    /// Esc, from the hook to the list. Claude starts the hook after its file has said that the turn is over, and even so it is never "Done".
    @Test(arguments: [("user", nil), ("system", .stopped)] as [(String, SessionRow.Status?)]) func aTurnThatWasBrokenOffIsNeverDone(source: String, status: SessionRow.Status?) async throws {
        try engine.start(in: SocketFolder(scratch.url))
        defer { engine.stop() }
        var seen: [SessionRow.Status] = []
        weak var shown: AgentsStore?
        let store = AgentsStore { seen += shown?.rows.map(\.status) ?? [] }
        shown = store
        let (reports, tell) = AsyncStream.makeStream(of: SourceReport.self)
        func session(_ activity: Session.Activity) -> Session {
            Session(id: SessionID(source: .claude, value: "s"), name: "s", folder: scratch.url, activity: activity, since: .now, processID: 1)
        }
        let following = Task { [engine] in await store.follow(engine.watching(StreamedSource(source: .claude, stream: reports))) }
        let hearing = Task { [engine] in await store.follow(engine.stops.stream()) }
        defer { [following, hearing].forEach { $0.cancel() } }
        tell.yield(.sessions([session(.working)]))
        #expect(await eventually { seen == [.working] })
        let helper = try HelperRun(of: "notch-hook-claude", ["--interrupted"], in: scratch, requirement: ownRequirement())
        tell.yield(.sessions([session(.idle)]))
        helper.send(Data(#"{"hook_event_name":"Interrupt","session_id":"s","source":"\#(source)","reason":"stop"}"#.utf8))
        let result = await helper.result()
        #expect(result.printed.isEmpty && result.complained.isEmpty && result.status == 0)
        #expect(await eventually { store.all.map(\.activity) == [.idle] })
        #expect(store.rows.map(\.status) == [status].compactMap(\.self) && !seen.contains(.finished))
        #expect(await cards { _ in true }.isEmpty)
    }

    /// The hook tells how the session works, and the card of its plan has it. Told with the gate shut too: the plan may come later.
    @Test func howASessionWorksIsOnTheCardOfItsPlan() async throws {
        try engine.start(in: SocketFolder(scratch.url))
        defer { engine.stop() }
        let told = try HelperRun(of: "notch-hook-claude", ["--mode"], in: scratch, requirement: ownRequirement())
        told.send(Data(#"{"hook_event_name":"UserPromptSubmit","session_id":"s","permission_mode":"acceptEdits","prompt":"x"}"#.utf8))
        let result = await told.result()
        #expect(result.printed.isEmpty && result.complained.isEmpty && result.status == 0)
        engine.gate.set(.wanted, true)
        engine.gate.set(.drawn, true)
        engine.gate.set(.shown, true)
        #expect(await eventually { await engine.broker.isAccepting })
        let hook = try HelperRun(of: "notch-hook-claude", ["--patience", "670"], in: scratch, requirement: ownRequirement(), environment: ["CLAUDE_CODE_ENTRYPOINT": "cli"])
        hook.send(Data(#"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/w","tool_name":"ExitPlanMode","tool_input":{"plan":"1. a","planFilePath":"/p.md"}}"#.utf8))
        let card = try #require(await cards { $0.count == 1 }.first)
        #expect(card.request.ask == .plan(Plan(text: "1. a", file: "/p.md", before: .acceptEdits)))
        #expect(await engine.broker.decide(card.id, .approvePlan(.acceptEdits)) == .sent)
        #expect(await String(decoding: hook.result().printed, as: UTF8.self).contains(#""mode":"acceptEdits""#))
    }

    @Test func whatIsAskedAtTheEndOfATurnIsToldOf() async throws {
        try engine.start(in: SocketFolder(scratch.url))
        defer { engine.stop() }
        var questions = engine.questions.stream().makeAsyncIterator()
        let helper = try HelperRun(of: "notch-hook-claude", ["--asked"], in: scratch, requirement: ownRequirement())
        helper.send(Data(#"{"hook_event_name":"PostToolUse","tool_name":"mcp__ccd_turn__wrap_up","session_id":"s","tool_input":{"ask":"Commit?","actions":[{"action":"commit"}]}}"#.utf8))
        let step = await questions.next(), result = await helper.result()
        #expect(step?.session == SessionID(source: .claude, value: "s") && step?.question == "Commit?")
        #expect(result.printed.isEmpty && result.status == 0)
        #expect(await cards { _ in true }.isEmpty)
    }

    @Test func aNoticeLetsTheHookGo() async throws {
        try await start()
        defer { engine.stop() }
        let result = await (try ask(tool: "ExitPlanMode")).result()
        #expect(result.printed.isEmpty && result.status == 0)
        #expect(await cards { !$0.isEmpty }.map(\.kind) == [.notice(.needsMoreThanYesOrNo)])
    }

    @Test func aHookThatIsStoppedTakesItsCardAway() async throws {
        try await start()
        defer { engine.stop() }
        let helper = try ask()
        let card = try #require(await cards { !$0.isEmpty }.first)
        helper.process.terminate()
        #expect(await cards { $0.isEmpty }.isEmpty)
        #expect(await engine.broker.decide(card.id, .allow) == .gone)
        #expect(await helper.result().printed.isEmpty)
    }

    @Test(arguments: [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification])
    func aMacNobodyLooksAtLetsTheHookGo(sign: Notification.Name) async throws {
        try await start()
        defer { engine.stop() }
        let helper = try ask()
        _ = await cards { !$0.isEmpty }
        // Only this process hears it, unlike the real one.
        NSWorkspace.shared.notificationCenter.post(name: sign, object: nil)
        #expect(await cards { $0.isEmpty }.isEmpty)
        #expect(await helper.result().printed.isEmpty)
    }

    /// A request that comes in the meantime goes straight back, and one that comes afterwards is taken in again.
    @Test(arguments: [
        (NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification),
        (NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification),
    ])
    func takesNoRequestUntilSomebodyIsBack(away: Notification.Name, back: Notification.Name) async throws {
        try await start()
        defer { engine.stop() }
        let first = try ask()
        _ = await cards { !$0.isEmpty }
        let center = NSWorkspace.shared.notificationCenter
        center.post(name: away, object: nil)
        #expect(await first.result().printed.isEmpty)
        #expect(await (try ask()).result().printed.isEmpty)
        #expect(await cards { _ in true }.isEmpty)
        center.post(name: back, object: nil)
        #expect(await eventually { await engine.broker.isAccepting })
        let last = try ask()
        #expect(await cards { !$0.isEmpty }.count == 1)
        engine.stop()
        #expect(await last.result().printed.isEmpty)
    }

    /// That sign goes to the whole Mac, so here its centre is one that only this process has.
    @Test func aLockedScreenLetsTheHookGo() async throws {
        let centre = OwnCentre()
        let method = try #require(class_getClassMethod(DistributedNotificationCenter.self, NSSelectorFromString("defaultCenter")))
        let own: @convention(block) (AnyObject) -> NotificationCenter = { _ in centre }
        let usual = method_setImplementation(method, imp_implementationWithBlock(own))
        defer { method_setImplementation(method, usual) }
        try await start()
        defer { engine.stop() }
        let helper = try ask()
        _ = await cards { !$0.isEmpty }
        centre.post(name: Notification.Name("com.apple.screenIsLocked"), object: nil)
        #expect(await cards { $0.isEmpty }.isEmpty)
        #expect(await helper.result().printed.isEmpty)
    }

    @Test func stoppingLetsTheHookGo() async throws {
        try await start()
        let helper = try ask()
        _ = await cards { !$0.isEmpty }
        engine.stop()
        let result = await helper.result()
        #expect(result.printed.isEmpty && result.status == 0)
        #expect(await cards { $0.isEmpty }.isEmpty)
    }

    @Test func takesNothingInBeforeItIsToldThatSomebodyIsThere() async {
        #expect(await !RequestEngine().broker.isAccepting)
    }

    @Test func aSecondCopyDoesNotStart() throws {
        try engine.start(in: SocketFolder(scratch.url))
        defer { engine.stop() }
        #expect(throws: SocketFolder.Failure.inUse) { try RequestEngine().start(in: SocketFolder(scratch.url)) }
    }

    @Test func theBrokerSeesTheSessions() async throws {
        try await start()
        defer { engine.stop() }
        let helper = try ask(session: "gone")
        _ = await cards { !$0.isEmpty }
        let session = Session(id: SessionID(source: .claude, value: "gone"), name: "", folder: scratch.url, activity: .working, since: .now, processID: 1)
        for await _ in engine.watching(ListSource([.sessions([session]), .nothing])).reports() {}
        #expect(await cards { $0.isEmpty }.isEmpty)
        #expect(await helper.result().printed.isEmpty)
    }
}
