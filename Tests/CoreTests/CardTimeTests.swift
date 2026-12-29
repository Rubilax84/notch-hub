@testable import Core
import Foundation
import Testing
import TestSupport

struct CardTimeTests {
    private let start = ContinuousClock.now

    private func at(_ seconds: Double) -> ContinuousClock.Instant { start + .seconds(seconds) }

    @Test func runsFromTheFrontAndOnlyOnce() {
        var time = CardTime(own: .seconds(60), latest: at(660))
        #expect(time.deadline == at(660), "behind another")
        #expect(time.begin(at: at(100)) && time.deadline == at(160))
        #expect(!time.begin(at: at(150)) && time.deadline == at(160), "no second time")
    }

    @Test func neverRunsPastWhatTheAskerWaits() {
        var time = CardTime(own: .seconds(600), latest: at(660))
        #expect(!time.begin(at: at(70)) && time.deadline == at(660))
        var exact = CardTime(own: .seconds(60), latest: at(60))
        #expect(!exact.begin(at: start) && exact.deadline == at(60))
        #expect(!exact.begin(at: at(-30)) && exact.deadline == at(60))
    }
}

/// Which card is in front, and how long each stands. By a clock of its own.
@Suite(.timeLimit(.minutes(1)))
struct CardsInLineTests {
    private let clock = TestClock()
    private let broker: RequestBroker
    private let start: ContinuousClock.Instant
    private static let plan = Ask.plan(Plan(text: "1. a", file: "/p.md"))
    private static let question = Ask.questions([Question(topic: "t", text: "Which?", options: [.init(label: "a", detail: ""), .init(label: "b", detail: "")], takesSeveral: false)])
    private static let leave = Ask.leave([.init(label: "command", text: "ls")])
    /// What the hub makes of a hook that waits 670 s.
    private static let told = Duration.seconds(660)

    init() {
        broker = RequestBroker(clock: clock)
        start = clock.now
    }

    @discardableResult
    private func ask(
        _ ask: Ask, waits patience: Duration? = told, obstacle: NoticeReason? = nil, session: String? = nil, source: AgentSource = .test, reply: FakeReply = FakeReply()
    ) async -> RequestID {
        let id = RequestID(), request = PermissionRequest(source: source, sessionID: session, folder: "/w", tool: "T", ask: ask)
        await broker.admit(IncomingRequest(id: id, request: request, obstacle: obstacle, patience: patience, reply: reply))
        return id
    }

    private func cards() async -> [RequestCard] {
        var iterator = await broker.snapshots().makeAsyncIterator()
        return await iterator.next() ?? []
    }

    /// When the card ends, in seconds from the start. `nil` for one that cannot be answered.
    private func end(of id: RequestID) async -> Double? {
        guard case .answerable(let deadline)? = await cards().first(where: { $0.id == id })?.kind else { return nil }
        return start.duration(to: deadline) / .seconds(1)
    }

    /// On to that second, once all timers are set.
    private func go(to seconds: Double, timers: Int) async {
        #expect(await eventually { clock.sleeping == timers })
        clock.advance(by: clock.now.duration(to: start + .seconds(seconds)))
        try? await Task.sleep(for: .milliseconds(20))
    }

    @Test func questionsAndPlansStandTenMinutesAndLeaveOne() async {
        for (ask, seconds) in [(Self.plan, 600.0), (Self.question, 600), (Self.leave, 60)] {
            let id = await self.ask(ask)
            #expect(await end(of: id) == seconds)
            await broker.leaveToAgent(id)
        }
    }

    /// As from a connection or a helper of before, and from Codex.
    @Test(arguments: [(Duration?.none, 60.0), (.seconds(60), 60), (.seconds(20), 20)])
    func nobodyStandsLongerThanTheAskerWaits(patience: Duration?, seconds: Double) async {
        for ask in [Self.plan, Self.question] {
            let id = await self.ask(ask, waits: patience)
            #expect(await end(of: id) == seconds)
            await broker.leaveToAgent(id)
        }
    }

    @Test func oneBehindAnotherHasItsWholeTimeOnceItIsInFront() async {
        let plan = FakeReply(), leave = FakeReply()
        let first = await ask(Self.plan, reply: plan), second = await ask(Self.leave, reply: leave)
        #expect(await end(of: second) == 660, "it waits its turn")
        await go(to: 599, timers: 2)
        #expect(!plan.isReleased && !leave.isReleased)
        #expect(await broker.decide(first, .approvePlan) == .sent)
        #expect(await end(of: second) == 659)
        await go(to: 658, timers: 1)
        #expect(!leave.isReleased)
        await go(to: 659, timers: 1)
        #expect(leave.isReleased)
        #expect(await cards().isEmpty)
    }

    /// Codex says nothing in its terminal meanwhile.
    @Test func oneBehindAnotherGoesWhenItsAskerWillWaitNoLonger() async {
        let codex = FakeReply(), old = FakeReply()
        await ask(Self.plan)
        await ask(Self.leave, waits: .seconds(20), reply: codex)
        await ask(Self.leave, waits: nil, reply: old)
        await go(to: 20, timers: 3)
        #expect(codex.isReleased && !old.isReleased)
        await go(to: 60, timers: 2)
        #expect(old.isReleased)
        #expect(await cards().count == 1)
    }

    @Test func aClickAtTheEndOfTheTimeIsHeldAgainstTheClock() async {
        for (seconds, delivery) in [(599.9, Delivery.sent), (600, .gone)] {
            let clock = TestClock(), broker = RequestBroker(clock: clock), id = RequestID(), reply = FakeReply()
            let request = PermissionRequest(source: .test, sessionID: nil, folder: nil, tool: nil, ask: Self.plan)
            await broker.admit(IncomingRequest(id: id, request: request, patience: Self.told, reply: reply))
            clock.advance(by: .seconds(seconds), wakes: false)
            #expect(await broker.decide(id, .approvePlan) == delivery)
            #expect(reply.sent == (delivery == .sent ? [.approvePlan] : []))
        }
    }

    // MARK: Cards that only tell something

    /// It was in front, a request came before it, and it comes again: with what is left of its time.
    @Test func aNoticeThatWentBehindGetsNoSecondTime() async {
        let notice = await ask(Self.leave, obstacle: .tooLong)
        await go(to: 30, timers: 1)
        let request = await ask(Self.leave)
        await go(to: 40, timers: 2)
        await broker.leaveToAgent(request)
        #expect(await cards().map(\.id) == [notice])
        await go(to: 59, timers: 1)
        #expect(await cards().map(\.id) == [notice])
        await go(to: 60, timers: 1)
        #expect(await cards().isEmpty)
    }

    @Test func aNoticeBehindARequestIsStillSeen() async {
        let request = await ask(Self.plan), notice = await ask(Self.plan, obstacle: .needsMoreThanYesOrNo)
        await go(to: 500, timers: 2)
        #expect(await broker.decide(request, .keepPlanning) == .sent)
        await go(to: 559, timers: 1)
        #expect(await cards().map(\.id) == [notice])
        await go(to: 560, timers: 1)
        #expect(await cards().isEmpty)
    }

    // MARK: The time is up

    @Test(arguments: [plan, question])
    func whoWasReadingIsToldWhereItGoesOn(ask: Ask) async {
        let reply = FakeReply(), id = await self.ask(ask, session: "s", reply: reply)
        await go(to: 599, timers: 1)
        #expect(await end(of: id) == 600)
        await go(to: 600, timers: 1)
        #expect(reply.isReleased && reply.sent.isEmpty)
        #expect(await cards().map(\.kind) == [.notice(.timeIsUp)])
        #expect(await broker.decide(id, .approvePlan) == .gone)
        #expect(reply.sent.isEmpty)
        await go(to: 607, timers: 1)
        #expect(await cards().count == 1)
        await go(to: 608, timers: 1)
        #expect(await cards().isEmpty)
    }

    /// One that ran out behind another is told of when its turn comes, but not for ever.
    @Test func thatIsToldAlsoOfOneThatWasNeverInFront() async {
        await ask(Self.plan)
        let old = await ask(Self.question, waits: nil)
        await go(to: 60, timers: 2)
        #expect(await cards().map(\.kind).last == .notice(.timeIsUp))
        await go(to: 600, timers: 2)
        await go(to: 608, timers: 2)
        #expect(await cards().map(\.id) == [old])
        await go(to: 615, timers: 1)
        #expect(await cards().map(\.id) == [old])
        await go(to: 616, timers: 1)
        #expect(await cards().isEmpty)
    }

    @Test func thatGoesOnceItWasAnsweredThere() async {
        let session = { (activity: Session.Activity, after: Double) in
            Session(id: SessionID(source: .test, value: "s"), name: "s", folder: URL(filePath: "/w"), activity: activity, since: .now + after, processID: 1)
        }
        await ask(Self.plan, session: "s")
        await broker.update([session(.waiting, 1)], of: .test)
        await go(to: 600, timers: 1)
        #expect(await cards().map(\.kind) == [.notice(.timeIsUp)])
        await broker.update([session(.waiting, 1)], of: .test)
        #expect(await cards().count == 1)
        await broker.update([session(.working, 2)], of: .test)
        #expect(await cards().isEmpty)
    }

    // MARK: How many

    @Test func aSourceThatNeverStopsAskingIsSentBack() async {
        for _ in 0..<RequestBroker.most { await ask(Self.leave, obstacle: .tooLong) }
        let more = FakeReply(), other = FakeReply()
        await ask(Self.leave, reply: more)
        await ask(Self.leave, source: AgentSource(name: "Claude", computer: "dev-vm"), reply: other)
        #expect(more.isReleased && !other.isReleased, "the others are not its concern")
        #expect(await cards().count == RequestBroker.most + 1)
    }
}
