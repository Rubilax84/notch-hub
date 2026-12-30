@testable import Core
import Foundation
import Synchronization
import Testing
import TestSupport

private extension AgentSource {
    static let server = AgentSource(name: "Claude", computer: "dev-vm")
}

private struct FakeSource: RequestSource {
    let stream: AsyncStream<RequestEvent>
    func events() -> AsyncStream<RequestEvent> { stream }
}

@Suite(.timeLimit(.minutes(1)))
struct RequestBrokerTests {
    private let clock = TestClock()
    private let broker: RequestBroker
    private let arrival = Date(timeIntervalSince1970: 1000)

    init() { broker = RequestBroker(lifetime: .seconds(60), clock: clock) }

    private func incoming(
        _ reply: FakeReply, session: String? = "s", obstacle: NoticeReason? = nil, id: RequestID = RequestID(), source: AgentSource = .test
    ) -> IncomingRequest {
        let request = PermissionRequest(source: source, sessionID: session, folder: "/tmp", tool: "Bash", parts: [.init(label: "command", text: "ls")])
        return IncomingRequest(id: id, request: request, obstacle: obstacle, arrived: arrival, reply: reply)
    }

    /// `after` counts from the arrival of the request.
    private func session(_ activity: Session.Activity, id: String = "s", after seconds: Double = 1, source: AgentSource = .test) -> Session {
        Session(id: SessionID(source: source, value: id), name: id, folder: URL(filePath: "/tmp"), activity: activity, since: arrival.addingTimeInterval(seconds), processID: 1)
    }

    private func cards() async -> [RequestCard] {
        var iterator = await broker.snapshots().makeAsyncIterator()
        return await iterator.next() ?? []
    }

    private func admitted(_ reply: FakeReply, session: String? = "s", obstacle: NoticeReason? = nil) async -> RequestID {
        let request = incoming(reply, session: session, obstacle: obstacle)
        await broker.admit(request)
        return request.id
    }

    private func waitUntil(_ condition: () async -> Bool) async {
        for _ in 0..<2000 where await !condition() { try? await Task.sleep(for: .milliseconds(1)) }
        #expect(await condition())
    }

    @Test func aSessionOfAnotherAppWithTheSameIdSaysNothing() async {
        let reply = FakeReply(), id = await admitted(reply)
        await broker.update([session(.waiting)], of: .test)
        let stranger = Session(
            id: SessionID(source: AgentSource(name: "Other"), value: "s"), name: "s", folder: URL(filePath: "/tmp"),
            activity: .idle, since: arrival.addingTimeInterval(5), processID: 2
        )
        await broker.update([session(.waiting), stranger], of: .test)
        #expect(await cards().map(\.id) == [id] && !reply.isReleased)
    }

    @Test(arguments: [Answer.allow, .deny], [Delivery.sent, .gone, .uncertain])
    func passesAnAnswerOnOnceAndTellsWhatBecameOfIt(answer: Answer, delivery: Delivery) async {
        let reply = FakeReply(delivery)
        let id = await admitted(reply)
        #expect(await broker.decide(id, answer) == delivery)
        #expect(await broker.decide(id, answer) == .gone) // no second try, whatever became of the first
        #expect(reply.sent == [answer])
        #expect(await cards().isEmpty)
        await waitUntil { clock.sleeping == 0 }
    }

    @Test func aDoubleClickDuringTheWriteSendsOnce() async {
        let (gate, opening) = AsyncStream.makeStream(of: Void.self)
        let reply = FakeReply(gate: gate)
        let id = await admitted(reply)
        async let first = broker.decide(id, .allow)
        await waitUntil { reply.sent.count == 1 }
        #expect(await cards().isEmpty) // gone from the screen before the write is through
        #expect(await broker.decide(id, .deny) == .gone)
        await broker.leaveToAgent(id)
        #expect(!reply.isReleased)
        opening.finish()
        #expect(await first == .sent)
        #expect(reply.sent == [.allow])
    }

    @Test func theDeadlineEndsARequest() async {
        let reply = FakeReply()
        let id = await admitted(reply)
        await waitUntil { clock.sleeping == 1 }
        clock.advance(by: .seconds(59))
        #expect(await cards().map(\.id) == [id])
        clock.advance(by: .seconds(1))
        await waitUntil { reply.isReleased }
        #expect(await cards().isEmpty)
        #expect(await broker.decide(id, .allow) == .gone)
        #expect(reply.sent.isEmpty)
    }

    @Test(arguments: [(59_999, Delivery.sent), (60_000, .gone), (90_000, .gone)])
    func aClickIsHeldAgainstTheClockNotTheTimer(milliseconds: Int, expected: Delivery) async {
        let reply = FakeReply()
        let id = await admitted(reply)
        clock.advance(by: .milliseconds(milliseconds), wakes: false)
        #expect(await broker.decide(id, .allow) == expected)
        #expect(reply.sent == (expected == .sent ? [.allow] : []))
        #expect(reply.isReleased == (expected == .gone))
        #expect(await cards().isEmpty)
    }

    @Test func oneCardTellsItsDeadline() async {
        _ = await admitted(FakeReply())
        #expect(await cards().map(\.kind) == [.answerable(deadline: clock.now.advanced(by: .seconds(60)))])
    }

    @Test func leavingItToTheAgentReleasesOnlyThatOne() async {
        let first = FakeReply(), second = FakeReply()
        let a = await admitted(first), b = await admitted(second)
        await broker.leaveToAgent(a)
        #expect(first.isReleased && !second.isReleased)
        #expect(await cards().map(\.id) == [b])
        #expect(await broker.decide(a, .allow) == .gone)
        #expect(first.sent.isEmpty)
    }

    @Test func sleepAndLockReleaseAll() async {
        let replies = [FakeReply(), FakeReply()]
        for reply in replies { _ = await admitted(reply) }
        await broker.releaseAll()
        #expect(replies.count { $0.isReleased } == 2)
        #expect(await cards().isEmpty)
    }

    @Test func identicalRequestsKeepTheirOwnAnswersAndTheirOrder() async {
        let first = FakeReply(), second = FakeReply()
        let a = await admitted(first), b = await admitted(second)
        #expect(await cards().map(\.id) == [a, b])
        #expect(await broker.decide(a, .deny) == .sent)
        #expect(await cards().map(\.id) == [b])
        #expect(await broker.decide(b, .allow) == .sent)
        #expect(first.sent == [.deny] && second.sent == [.allow])
    }

    /// A server can ask in any number. It is never put before the card in front, nor before one of this Mac, and no server hides another.
    @Test func thoseOfThisMacComeBeforeThoseOfServers() async {
        let other = AgentSource(name: "Codex", computer: "other")
        func admit(_ source: AgentSource, _ obstacle: NoticeReason? = nil) async -> RequestID {
            let request = incoming(FakeReply(), obstacle: obstacle, source: source)
            await broker.admit(request)
            return request.id
        }
        let front = await admit(.server), second = await admit(.server), third = await admit(.server), here = await admit(.test)
        #expect(await cards().map(\.id) == [front, here, second, third])
        let hereToo = await admit(.test), there = await admit(other), thereToo = await admit(other), fourth = await admit(.server)
        #expect(await cards().map(\.id) == [front, here, hereToo, there, second, thereToo, third, fourth])
        await broker.leaveToAgent(front)
        #expect(await cards().first?.id == here)
        for id in [here, hereToo, there] { await broker.leaveToAgent(id) }
        #expect(await cards().map(\.id) == [second, thereToo, third, fourth])
        let late = await admit(.test)
        #expect(await cards().map(\.id) == [second, late, thereToo, third, fourth], "the one in front stays there")
    }

    @Test func aNoticeIsNoFront() async {
        await broker.admit(incoming(FakeReply(), obstacle: .tooLong, source: .server))
        let first = incoming(FakeReply(), source: .server), here = incoming(FakeReply())
        await broker.admit(first)
        await broker.admit(here)
        #expect(await cards().inOrderOfShowing.map(\.id).prefix(2) == [first.id, here.id])
    }

    @Test func theSameConnectionTwiceIsRefused() async {
        let first = FakeReply(), second = FakeReply()
        let request = incoming(first)
        await broker.admit(request)
        await broker.admit(incoming(second, id: request.id))
        #expect(second.isReleased && !first.isReleased)
        #expect(await cards().count == 1)
    }

    // MARK: Notices

    @Test func whatCannotBeAnsweredIsReleasedAtOnce() async {
        let reply = FakeReply()
        let id = await admitted(reply, obstacle: .needsMoreThanYesOrNo)
        #expect(reply.isReleased)
        #expect(await cards().map(\.kind) == [.notice(.needsMoreThanYesOrNo)])
        #expect(await broker.decide(id, .allow) == .gone)
        #expect(reply.sent.isEmpty)
        #expect(await cards().count == 1) // a click on it does not take it away either
        await broker.leaveToAgent(id)
        #expect(await cards().isEmpty)
    }

    /// An asker that cannot wait for long gets a shorter card, never a longer one, and a notice of its stands no longer than its other cards.
    @Test(arguments: [(Duration.seconds(20), nil, 20.0), (.seconds(90), nil, 60), (nil, nil, 60), (.seconds(20), .tooLong, 20), (nil, .tooLong, 60)] as [(Duration?, NoticeReason?, Double)])
    func aCardStandsNoLongerThanItsAskerWaits(patience: Duration?, obstacle: NoticeReason?, seconds: Double) async {
        let start = clock.now
        await broker.admit(IncomingRequest(
            id: RequestID(), request: PermissionRequest(source: .test, sessionID: nil, folder: nil, tool: nil, parts: []), obstacle: obstacle, patience: patience, reply: FakeReply()
        ))
        if obstacle == nil { #expect(await cards().first?.kind == .answerable(deadline: start.advanced(by: .seconds(seconds)))) }
        clock.advance(by: .seconds(seconds - 1))
        try? await Task.sleep(for: .milliseconds(30)) // time for one that is over too soon
        #expect(await cards().count == 1)
        clock.advance(by: .seconds(2))
        await waitUntil { await cards().isEmpty }
        #expect(await cards().isEmpty)
    }

    @Test func aNoticeEndsWithTheWaitAndWithTheDeadline() async {
        _ = await admitted(FakeReply(), obstacle: .unreadable)
        await broker.update([session(.waiting)], of: .test)
        #expect(await cards().count == 1)
        await broker.update([session(.working, after: 2)], of: .test)
        #expect(await cards().isEmpty)

        _ = await admitted(FakeReply(), session: nil, obstacle: .unreadable)
        await broker.update([], of: .test)
        #expect(await cards().count == 1)
        await waitUntil { clock.sleeping == 1 }
        clock.advance(by: .seconds(60))
        await waitUntil { await cards().isEmpty }
    }

    // MARK: Sessions

    @Test(arguments: [Session.Activity.working, .idle, .unknown])
    func aSessionThatGoesOnTurnsItsCardIntoANotice(next: Session.Activity) async {
        let reply = FakeReply(), other = FakeReply()
        let id = await admitted(reply), b = await admitted(other, session: "b")
        await waitUntil { clock.sleeping == 2 }
        await broker.update([session(.waiting), session(.waiting, id: "b")], of: .test)
        clock.advance(by: .seconds(30))
        await broker.update([session(next, after: 2), session(.waiting, id: "b")], of: .test)
        #expect(reply.isReleased && !other.isReleased)
        #expect(await cards().map(\.id) == [id, b])
        #expect(await cards().first?.kind == .notice(.checkInAgent))
        #expect(await broker.decide(id, .allow) == .gone)
        #expect(reply.sent.isEmpty)

        // The notice stands for a short time of its own, not for what was left of the card's.
        await waitUntil { clock.sleeping == 2 }
        clock.advance(by: .seconds(7))
        try? await Task.sleep(for: .milliseconds(20))
        #expect(await cards().map(\.id) == [id, b])
        clock.advance(by: .seconds(1))
        await waitUntil { await cards().map(\.id) == [b] }
        #expect(!other.isReleased, "what can still be answered is not in the way of it any more")
        clock.advance(by: .seconds(22))
        await waitUntil { other.isReleased }
    }

    /// Answered in the agent's window: nobody has to look there any more.
    @Test func theNoticeToLookElsewhereGoesOnceTheSessionWorksOn() async {
        let first = await admitted(FakeReply()), notice = await admitted(FakeReply(), obstacle: .unreadable), later = FakeReply()
        await broker.update([session(.working)], of: .test)
        #expect(await cards().map(\.id) == [first, notice], "at work from before it asked")
        await broker.update([session(.waiting)], of: .test)
        await broker.update([session(.idle, after: 2)], of: .test)
        #expect(await cards().map(\.kind) == [.notice(.checkInAgent)])
        await broker.update([session(.idle, after: 2)], of: .test)
        await broker.update([session(.unknown, after: 2)], of: .test)
        #expect(await cards().count == 1, "that is no work")
        let next = await admitted(later)
        await broker.update([session(.working, after: 3)], of: .test)
        #expect(await cards().map(\.id) == [next] && !later.isReleased, "a request that came meanwhile stays")
    }

    /// Exact to the millisecond it would keep the processor from resting, and nobody sees the difference.
    @Test func theEndOfACardMayBeATenthOfASecondLate() async {
        _ = await admitted(FakeReply())
        await waitUntil { clock.sleeping == 1 }
        #expect(clock.tolerances == [.milliseconds(100)])
    }

    @Test func shutItSendsEveryRequestBackAtOnce() async {
        let open = FakeReply(), notice = FakeReply(), late = FakeReply(), lateNotice = FakeReply(), after = FakeReply(), id = RequestID()
        await broker.admit(incoming(open, id: id))
        await broker.admit(incoming(notice, obstacle: .needsMoreThanYesOrNo))
        await broker.setAccepting(false)
        #expect(open.isReleased && open.sent.isEmpty)
        #expect(await broker.decide(id, .allow) == .gone)
        await broker.admit(incoming(late))
        await broker.admit(incoming(lateNotice, obstacle: .needsMoreThanYesOrNo))
        #expect(late.isReleased && lateNotice.isReleased)
        var cards = await broker.snapshots().makeAsyncIterator()
        #expect(await cards.next() == [])
        await broker.setAccepting(true)
        let next = RequestID()
        await broker.admit(incoming(after, id: next))
        #expect(await cards.next()?.map(\.id) == [next])
        #expect(!after.isReleased)
    }

    /// The list may be old by then: a session on it that is gone from the next one has not ended, it was only never seen.
    @Test func shutItForgetsTheSessions() async {
        let reply = FakeReply()
        await broker.update([session(.working)], of: .test)
        await broker.setAccepting(false)
        await broker.setAccepting(true)
        await broker.admit(incoming(reply))
        await broker.update([], of: .test)
        #expect(!reply.isReleased)
    }

    @Test func aTimerThatWentOffTooLateDoesNotEndTheNotice() async {
        let clock = TestClock(hearsCancellation: false)
        let broker = RequestBroker(lifetime: .seconds(60), clock: clock)
        await broker.admit(incoming(FakeReply()))
        await waitUntil { clock.sleeping == 1 }
        clock.advance(by: .seconds(55)) // the timer of the card, which has not heard that it was called off, goes off first
        await broker.update([session(.waiting)], of: .test)
        await broker.update([session(.working, after: 2)], of: .test)
        await waitUntil { clock.sleeping == 2 }
        clock.advance(by: .seconds(5))
        try? await Task.sleep(for: .milliseconds(20))
        var cards = await broker.snapshots().makeAsyncIterator()
        #expect(await cards.next()?.map(\.kind) == [.notice(.checkInAgent)])
        clock.advance(by: .seconds(3))
        #expect(await cards.next() == [])
    }

    @Test(arguments: [
        [Session.Activity.working],                 // not seen waiting yet
        [.working, .idle],
        [.waiting, .waiting],
        [.working, .waiting],
    ])
    func aSessionThatHasNotLeftItsWaitChangesNothing(steps: [Session.Activity]) async {
        let reply = FakeReply()
        let id = await admitted(reply)
        for (index, step) in steps.enumerated() { await broker.update([session(step, after: Double(index))], of: .test) }
        #expect(!reply.isReleased)
        #expect(await broker.decide(id, .allow) == .sent)
    }

    @Test func aWaitSeenBeforeTheRequestCameCounts() async {
        let reply = FakeReply()
        await broker.update([session(.waiting, after: -0.1)], of: .test)
        _ = await admitted(reply)
        #expect(!reply.isReleased)
        await broker.update([session(.idle, after: 5)], of: .test)
        #expect(reply.isReleased)
    }

    /// Two requests in a row: the news that the first wait ended comes after the second request.
    @Test func theEndOfAnEarlierWaitIsNotTakenForThisOne() async {
        let reply = FakeReply()
        await broker.update([session(.waiting, after: -9)], of: .test)
        _ = await admitted(reply)
        await broker.update([session(.working, after: -0.5)], of: .test)
        #expect(!reply.isReleased)
        await broker.update([session(.waiting, after: 0.1)], of: .test)
        await broker.update([session(.working, after: 0)], of: .test)
        #expect(reply.isReleased)
    }

    @Test func aSessionListedTwiceWaitsWhileOneOfThemDoes() async {
        let reply = FakeReply()
        _ = await admitted(reply)
        await broker.update([session(.waiting), session(.idle, after: 2)], of: .test)
        await broker.update([session(.idle, after: 2), session(.waiting)], of: .test)
        #expect(!reply.isReleased)
        await broker.update([session(.idle, after: 2), session(.working, after: -5)], of: .test)
        #expect(reply.isReleased)
    }

    @Test func theEndOfASessionEndsItsCards() async {
        let known = FakeReply(), later = FakeReply(), notice = FakeReply()
        _ = await admitted(known)
        let b = await admitted(later, session: "b")
        _ = await admitted(notice, obstacle: .tooLong)
        await broker.update([session(.working)], of: .test)
        #expect(!known.isReleased)
        await broker.update([], of: .test)
        #expect(known.isReleased)
        #expect(await cards().map(\.id) == [b]) // its session is not known yet, so it cannot have ended
        #expect(!later.isReleased)
    }

    @Test func aSessionKnownBeforeTheRequestCanEnd() async {
        let reply = FakeReply()
        await broker.update([session(.working)], of: .test)
        _ = await admitted(reply)
        await broker.update([], of: .test)
        #expect(reply.isReleased)
    }

    // MARK: Several computers

    /// The same agent, the same ids, another computer.
    @Test func theListOfOneSourceSaysNothingOfAnother() async {
        let here = FakeReply(), there = FakeReply()
        await broker.admit(incoming(here))
        await broker.admit(incoming(there, source: .server))
        await broker.update([session(.waiting)], of: .test)
        await broker.update([session(.waiting, source: .server)], of: .server)
        await broker.update([session(.working, after: 2, source: .server)], of: .server)
        #expect(there.isReleased && !here.isReleased)
        await broker.update([], of: .server)
        #expect(await cards().map(\.request.source) == [.test] && !here.isReleased)
        await broker.update([], of: .test)
        #expect(here.isReleased)
    }

    @Test func aRequestIsHeldAgainstTheListOfItsOwnSource() async {
        let here = FakeReply(), there = FakeReply()
        await broker.update([session(.working)], of: .test)
        await broker.update([], of: .server) // does not stand in the place of the other list
        await broker.admit(incoming(here))
        await broker.admit(incoming(there, source: .server))
        await broker.update([], of: .server)
        #expect(!there.isReleased, "its session is not known yet, so it cannot have ended")
        await broker.update([], of: .test)
        #expect(here.isReleased)
    }

    @Test func aConnectionThatEndsLetsGoOnlyWhatCameByIt() async {
        let (first, one) = AsyncStream.makeStream(of: RequestEvent.self), (second, two) = AsyncStream.makeStream(of: RequestEvent.self)
        let ending = Task { await broker.follow(FakeSource(stream: first)) }
        let going = Task { await broker.follow(FakeSource(stream: second)) }
        let gone = FakeReply(), notice = FakeReply(), stays = FakeReply(), alone = FakeReply()
        let request = incoming(stays, source: .server)
        one.yield(.arrived(incoming(gone)))
        one.yield(.arrived(incoming(notice, obstacle: .tooLong)))
        two.yield(.arrived(request))
        await broker.admit(incoming(alone))
        await waitUntil { await cards().count == 4 }

        one.yield(.closed(request.id)) // not its own to tell of
        one.yield(.arrived(incoming(FakeReply(), id: request.id))) // nor to put in the place of the other
        one.finish()
        await ending.value
        #expect(gone.isReleased && !stays.isReleased && !alone.isReleased)
        #expect(await cards().count == 2)
        #expect(await broker.decide(request.id, .allow) == .sent)
        #expect(stays.sent == [.allow])
        two.finish()
        await going.value
        #expect(!alone.isReleased)
    }

    // MARK: The source and the watchers

    @Test func followsASourceAndLetsGoWhenItEnds() async {
        let (stream, events) = AsyncStream.makeStream(of: RequestEvent.self)
        let following = Task { await broker.follow(FakeSource(stream: stream)) }
        let closed = FakeReply(), notice = FakeReply(), left = FakeReply()
        let requests = [incoming(closed), incoming(notice, obstacle: .tooLong), incoming(left)]
        requests.forEach { events.yield(.arrived($0)) }
        events.yield(.closed(requests[0].id))
        events.yield(.closed(requests[1].id)) // it was the broker who hung up on this one
        events.yield(.closed(RequestID()))
        await waitUntil { await cards().map(\.id) == [requests[1].id, requests[2].id] }
        #expect(await broker.decide(requests[0].id, .allow) == .gone)
        #expect(closed.sent.isEmpty && !left.isReleased)
        events.finish()
        await following.value
        #expect(left.isReleased)
        #expect(await cards().isEmpty)
    }

    @Test func everyWatcherGetsTheWholeList() async {
        var first = await broker.snapshots().makeAsyncIterator()
        #expect(await first.next() == [])
        let id = await admitted(FakeReply())
        var second = await broker.snapshots().makeAsyncIterator()
        #expect(await first.next()?.map(\.id) == [id])
        #expect(await second.next()?.map(\.id) == [id])
        _ = await broker.decide(id, .deny)
        #expect(await first.next() == [])
        #expect(await second.next() == [])
    }

    /// Whoever comes first, there is at most one answer, and none that is not reported.
    @Test func racesEndInOneWay() async {
        for round in 0..<90 {
            let reply = FakeReply()
            let (stream, events) = AsyncStream.makeStream(of: RequestEvent.self)
            let request = incoming(reply)
            await broker.admit(request)
            events.yield(.closed(request.id))
            events.finish()
            let results = await withTaskGroup(of: Delivery?.self) { group in
                group.addTask { await broker.decide(request.id, .allow) }
                group.addTask { await broker.decide(request.id, .deny) }
                switch round % 3 {
                case 0: group.addTask { await broker.follow(FakeSource(stream: stream)); return nil }
                case 1: group.addTask { clock.advance(by: .seconds(60)); return nil }
                default: group.addTask { await broker.leaveToAgent(request.id); return nil }
                }
                return await group.reduce(into: []) { $0.append($1) }
            }
            #expect(reply.sent.count == results.count { $0 == .sent })
            #expect(reply.sent.count <= 1)
            await waitUntil { await cards().isEmpty }
            #expect(reply.isReleased == reply.sent.isEmpty)
        }
    }
}

struct ObservedSessionSourceTests {
    private func session(_ id: String) -> Session {
        Session(id: SessionID(source: .test, value: id), name: id, folder: URL(filePath: "/tmp"), activity: .idle, since: .distantPast, processID: 1)
    }

    @Test func showsEachListToTheObserverFirst() async {
        let seen = Mutex<[Int]>([])
        let source = ObservedSessionSource(ListSource([.nothing, .sessions([session("a")])], source: .server)) { list, whose in
            #expect(whose == .server)
            seen.withLock { $0.append(list.count) }
        }
        var last: SourceReport?
        for await report in source.reports() {
            last = report
            #expect(seen.withLock { $0.contains(report.sessions.count) })
        }
        #expect(last == .sessions([session("a")]) && source.source == .server)
        #expect(seen.withLock { $0 } == [0, 1])
    }

    @Test func aFailingSourceStillShowsWhatItCanRead() async {
        let seen = Mutex<[[String]]>([])
        let source = ObservedSessionSource(ListSource([.failing(.noAccess, showing: [session("b")])])) { list, _ in
            seen.withLock { $0.append(list.map(\.name)) }
        }
        var reports: [SourceReport] = []
        for await report in source.reports() { reports.append(report) }
        #expect(reports == [.failing(.noAccess, showing: [session("b")])])
        #expect(seen.withLock { $0 } == [["b"]])
    }
}

struct SessionIDTests {
    @Test func twoAppsMayUseTheSameId() {
        let other = AgentSource(name: "Other")
        #expect(SessionID(source: .test, value: "1") != SessionID(source: other, value: "1"))
        #expect(SessionID(source: .test, value: "1") != SessionID(source: .server, value: "1"), "nor is the same app on another computer")
        let request = PermissionRequest(source: other, sessionID: "1", folder: nil, tool: nil, parts: [])
        #expect(request.session == SessionID(source: other, value: "1"))
        #expect(PermissionRequest(source: other, sessionID: nil, folder: nil, tool: nil, parts: []).session == nil)
    }
}
