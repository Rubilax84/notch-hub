@testable import Core
import Foundation
import Synchronization
import Testing
import TestSupport

/// Time that moves only when told to.
private final class TestClock: Clock, Sendable {
    typealias Instant = ContinuousClock.Instant
    private struct State {
        var now = ContinuousClock.now
        var sleepers: [UUID: (Instant, CheckedContinuation<Void, any Error>)] = [:]
    }

    private let state = Mutex(State())
    private let hearsCancellation: Bool

    /// A clock that does not hear a cancellation stands for a timer that had gone off just before it.
    init(hearsCancellation: Bool = true) { self.hearsCancellation = hearsCancellation }

    var now: Instant { state.withLock { $0.now } }
    var minimumResolution: Duration { .zero }
    var sleeping: Int { state.withLock { $0.sleepers.count } }

    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let isOver = state.withLock { state in
                    if Task.isCancelled || state.now >= deadline { return true }
                    state.sleepers[id] = (deadline, continuation)
                    return false
                }
                if isOver { continuation.resume(with: Result { try Task.checkCancellation() }) }
            }
        } onCancel: {
            guard hearsCancellation else { return }
            state.withLock { $0.sleepers.removeValue(forKey: id) }?.1.resume(throwing: CancellationError())
        }
    }

    /// `wakes: false` is a Mac whose timers have not come round yet.
    func advance(by time: Duration, wakes: Bool = true) {
        let due = state.withLock { state in
            state.now = state.now.advanced(by: time)
            guard wakes else { return [CheckedContinuation<Void, any Error>]() }
            let ids = state.sleepers.filter { $0.value.0 <= state.now }.map(\.key)
            return ids.compactMap { state.sleepers.removeValue(forKey: $0)?.1 }
        }
        due.forEach { $0.resume() }
    }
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

    private func incoming(_ reply: FakeReply, session: String? = "s", obstacle: NoticeReason? = nil, id: RequestID = RequestID()) -> IncomingRequest {
        let request = PermissionRequest(sessionID: session, folder: "/tmp", tool: "Bash", parts: [.init(label: "command", text: "ls")])
        return IncomingRequest(id: id, request: request, obstacle: obstacle, arrived: arrival, reply: reply)
    }

    /// `after` counts from the arrival of the request.
    private func session(_ activity: Session.Activity, id: String = "s", after seconds: Double = 1) -> Session {
        Session(id: id, name: id, folder: URL(filePath: "/tmp"), activity: activity, since: arrival.addingTimeInterval(seconds), processID: 1)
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

    @Test(arguments: [Decision.allow, .deny], [Delivery.sent, .gone, .uncertain])
    func passesAnAnswerOnOnceAndTellsWhatBecameOfIt(decision: Decision, delivery: Delivery) async {
        let reply = FakeReply(delivery)
        let id = await admitted(reply)
        #expect(await broker.decide(id, decision) == delivery)
        #expect(await broker.decide(id, decision) == .gone) // no second try, whatever became of the first
        #expect(reply.sent == [decision])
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

    @Test func aNoticeEndsWithTheWaitAndWithTheDeadline() async {
        _ = await admitted(FakeReply(), obstacle: .unreadable)
        await broker.update([session(.waiting)])
        #expect(await cards().count == 1)
        await broker.update([session(.working, after: 2)])
        #expect(await cards().isEmpty)

        _ = await admitted(FakeReply(), session: nil, obstacle: .unreadable)
        await broker.update([])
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
        await broker.update([session(.waiting), session(.waiting, id: "b")])
        clock.advance(by: .seconds(30))
        await broker.update([session(next, after: 2), session(.waiting, id: "b")])
        #expect(reply.isReleased && !other.isReleased)
        #expect(await cards().map(\.id) == [id, b])
        #expect(await cards().first?.kind == .notice(.checkInAgent))
        #expect(await broker.decide(id, .allow) == .gone)
        #expect(reply.sent.isEmpty)

        // The notice stands for a time of its own, not for what was left of the card's.
        await waitUntil { clock.sleeping == 2 }
        clock.advance(by: .seconds(30))
        await waitUntil { other.isReleased }
        #expect(await cards().map(\.id) == [id])
        clock.advance(by: .seconds(30))
        await waitUntil { await cards().isEmpty }
    }

    @Test func aTimerThatWentOffTooLateDoesNotEndTheNotice() async {
        let clock = TestClock(hearsCancellation: false)
        let broker = RequestBroker(lifetime: .seconds(60), clock: clock)
        await broker.admit(incoming(FakeReply()))
        await waitUntil { clock.sleeping == 1 }
        clock.advance(by: .seconds(30))
        await broker.update([session(.waiting)])
        await broker.update([session(.working, after: 2)])
        await waitUntil { clock.sleeping == 2 }
        clock.advance(by: .seconds(30))
        try? await Task.sleep(for: .milliseconds(20))
        var cards = await broker.snapshots().makeAsyncIterator()
        #expect(await cards.next()?.map(\.kind) == [.notice(.checkInAgent)])
        clock.advance(by: .seconds(30))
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
        for (index, step) in steps.enumerated() { await broker.update([session(step, after: Double(index))]) }
        #expect(!reply.isReleased)
        #expect(await broker.decide(id, .allow) == .sent)
    }

    @Test func aWaitSeenBeforeTheRequestCameCounts() async {
        let reply = FakeReply()
        await broker.update([session(.waiting, after: -0.1)])
        _ = await admitted(reply)
        #expect(!reply.isReleased)
        await broker.update([session(.idle, after: 5)])
        #expect(reply.isReleased)
    }

    /// Two requests in a row: the news that the first wait ended comes after the second request.
    @Test func theEndOfAnEarlierWaitIsNotTakenForThisOne() async {
        let reply = FakeReply()
        await broker.update([session(.waiting, after: -9)])
        _ = await admitted(reply)
        await broker.update([session(.working, after: -0.5)])
        #expect(!reply.isReleased)
        await broker.update([session(.waiting, after: 0.1)])
        await broker.update([session(.working, after: 0)])
        #expect(reply.isReleased)
    }

    @Test func aSessionListedTwiceWaitsWhileOneOfThemDoes() async {
        let reply = FakeReply()
        _ = await admitted(reply)
        await broker.update([session(.waiting), session(.idle, after: 2)])
        await broker.update([session(.idle, after: 2), session(.waiting)])
        #expect(!reply.isReleased)
        await broker.update([session(.idle, after: 2), session(.working, after: -5)])
        #expect(reply.isReleased)
    }

    @Test func theEndOfASessionEndsItsCards() async {
        let known = FakeReply(), later = FakeReply(), notice = FakeReply()
        _ = await admitted(known)
        let b = await admitted(later, session: "b")
        _ = await admitted(notice, obstacle: .tooLong)
        await broker.update([session(.working)])
        #expect(!known.isReleased)
        await broker.update([])
        #expect(known.isReleased)
        #expect(await cards().map(\.id) == [b]) // its session is not known yet, so it cannot have ended
        #expect(!later.isReleased)
    }

    @Test func aSessionKnownBeforeTheRequestCanEnd() async {
        let reply = FakeReply()
        await broker.update([session(.working)])
        _ = await admitted(reply)
        await broker.update([])
        #expect(reply.isReleased)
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
    private struct Fake: SessionSource {
        let lists: [[Session]]
        func snapshots() -> AsyncStream<[Session]> { 
            AsyncStream { continuation in
                lists.forEach { continuation.yield($0) }
                continuation.finish()
            }
        }
    }

    @Test func showsEachListToTheObserverFirst() async {
        let session = Session(id: "a", name: "a", folder: URL(filePath: "/tmp"), activity: .idle, since: .now, processID: 1)
        let seen = Mutex<[Int]>([])
        let source = ObservedSessionSource(Fake(lists: [[], [session]])) { list in seen.withLock { $0.append(list.count) } }
        var last: [Session]?
        for await list in source.snapshots() {
            last = list
            #expect(seen.withLock { $0.contains(list.count) })
        }
        #expect(last == [session])
        #expect(seen.withLock { $0 } == [0, 1])
    }
}
