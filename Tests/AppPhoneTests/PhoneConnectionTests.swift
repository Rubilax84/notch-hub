import Foundation
@testable import NotchHub
@testable import PhoneRelay
import Testing
import TestSupport

@MainActor @Suite(.timeLimit(.minutes(1)))
struct PhoneConnectionTests {
    @MainActor
    private final class Bench {
        let line = FakeLine(), keeper: FakeKeeping, clock = TestClock()
        private(set) lazy var connection = PhoneConnection(line, keeper, pace: .init(clock))
        var changes: [PhoneConnection.Change] = []

        init(_ kept: KeptLink? = nil) {
            keeper = FakeKeeping(kept)
            connection.onChange = { [weak self] in self?.changes.append($0) }
        }

        func isOffered() async -> Bool { await eventually { connection.state == .offered(FakeLine.link) && clock.sleeping == 1 } }

        /// To where the link is shown.
        func offer() async -> Bool {
            await connection.load(isExpected: false)
            connection.connect()
            return await isOffered()
        }

        /// The next question comes, and its answer.
        func look() async -> Bool {
            let before = line.states
            clock.advance(by: .seconds(3))
            return await eventually { line.states == before + 1 && (clock.sleeping == 1 || connection.state != .offered(FakeLine.link)) }
        }
    }

    private let anna = KeptLink(secret: .made("k"), name: "Anna")

    @Test func whatWasKeptIsReadOnce() async {
        let bench = Bench(anna)
        #expect(bench.connection.state == .unknown && bench.keeper.reads == 0)
        await bench.connection.load(isExpected: true)
        #expect(bench.connection.state == .connected(name: "Anna") && bench.connection.secret == anna.secret && bench.changes == [.found])
        await bench.connection.load(isExpected: true)
        #expect(bench.keeper.reads == 1 && bench.line.asked == [], "the relay is not asked for it")
    }

    @Test(arguments: [true, false]) func thatNothingWasKeptIsToldToWhoExpectsIt(isExpected: Bool) async {
        let bench = Bench()
        await bench.connection.load(isExpected: isExpected)
        #expect(bench.connection.state == .none && bench.connection.trouble == (isExpected ? .forgotten : nil) && bench.changes == [.ended])
    }

    @Test func twoWhoAskAtOnceAreToldOnce() async {
        let bench = Bench(anna)
        async let first: Void = bench.connection.load(isExpected: true)
        async let second: Void = bench.connection.load(isExpected: true)
        _ = await (first, second)
        #expect(bench.changes == [.found])
    }

    @Test func itIsConnectedOnceSomebodyHasTakenTheLink() async {
        let bench = Bench()
        #expect(await bench.offer())
        #expect(bench.keeper.kept == nil && bench.connection.secret == nil)
        #expect(await bench.look() && bench.keeper.kept == nil, "nothing is written down before")
        bench.line.state = .success(.connected(name: "Anna"))
        #expect(await bench.look())
        #expect(await eventually { bench.connection.state == .connected(name: "Anna") })
        #expect(bench.keeper.kept == KeptLink(secret: .made("a"), name: "Anna") && bench.connection.secret == .made("a") && bench.changes == [.ended, .begun])
        bench.clock.advance(by: .seconds(60))
        for _ in 0..<50 { await Task.yield() }
        #expect(bench.line.states == 2 && bench.clock.sleeping == 0 && bench.line.removed == [], "nobody asks any more")
    }

    @Test func pressedTwiceItAsksForOneLink() async {
        let bench = Bench()
        bench.connection.connect()
        #expect(bench.connection.state == .unknown, "not before it is known whether there is one")
        await bench.connection.load(isExpected: false)
        bench.connection.connect()
        bench.connection.connect()
        #expect(bench.connection.state == .asking)
        #expect(await bench.isOffered())
        bench.connection.connect()
        #expect(bench.line.asked == [.offer])
        let connected = Bench(anna)
        await connected.connection.load(isExpected: false)
        connected.connection.connect()
        #expect(connected.connection.state == .connected(name: "Anna") && connected.line.asked == [])
        bench.connection.cancel()
    }

    @Test(arguments: [(.unreachable, .unreachable), (.busy, .busy), (.refused, .refused)] as [(PhoneFailure, PhoneConnection.Trouble)])
    func withoutALinkItSaysWhy(failure: PhoneFailure, trouble: PhoneConnection.Trouble) async {
        let bench = Bench()
        bench.line.failsToOffer = failure
        await bench.connection.load(isExpected: false)
        bench.connection.connect()
        #expect(await eventually { bench.connection.state == .none && bench.connection.trouble == trouble })
        bench.line.failsToOffer = nil
        bench.connection.connect()
        #expect(bench.connection.trouble == nil)
        #expect(await bench.isOffered())
        bench.connection.cancel()
    }

    @Test func aFailureOnTheWayEndsNothing() async {
        let bench = Bench()
        #expect(await bench.offer())
        bench.line.state = .failure(.unreachable)
        #expect(await bench.look() && bench.connection.state == .offered(FakeLine.link) && bench.connection.trouble == .unreachable)
        bench.line.state = .success(.waiting)
        #expect(await bench.look() && bench.connection.trouble == nil)
        bench.line.state = .failure(.notLinked)
        #expect(await bench.look() && bench.connection.state == .none && bench.connection.trouble == .tooOld && bench.clock.sleeping == 0)
    }

    @Test func cancelledTheLinkIsGone() async {
        let bench = Bench()
        #expect(await bench.offer())
        bench.connection.cancel()
        #expect(bench.connection.state == .none && bench.connection.trouble == nil)
        #expect(await eventually { bench.line.removed == [.made("a")] && bench.clock.sleeping == 0 } && bench.line.states == 0 && bench.keeper.kept == nil)
        bench.connection.cancel()
        bench.connection.leave()
        #expect(bench.connection.state == .none && bench.line.removed.count == 1)
    }

    /// Before the relay has answered: nobody has seen that link.
    @Test(arguments: [true, false]) func cancelledEarlyNothingIsShownLater(isAnswered: Bool) async {
        let bench = Bench()
        await bench.connection.load(isExpected: false)
        bench.line.isHeld = true
        if !isAnswered { bench.line.failsToOffer = .unreachable }
        bench.connection.connect()
        #expect(await eventually { bench.line.isAwaited })
        bench.connection.cancel()
        #expect(bench.connection.state == .none)
        bench.line.letGo()
        #expect(await eventually { bench.line.removed == (isAnswered ? [.made("a")] : []) })
        for _ in 0..<50 { await Task.yield() }
        #expect(bench.connection.state == .none && bench.connection.trouble == nil && bench.clock.sleeping == 0)
    }

    /// An answer that was on its way when the user cancelled.
    @Test(arguments: [.success(.connected(name: "Anna")), .success(.waiting), .failure(.unreachable)] as [Result<PhoneState, PhoneFailure>])
    func cancelledWhileItAsksTheAnswerCountsNoMore(answer: Result<PhoneState, PhoneFailure>) async {
        let bench = Bench()
        #expect(await bench.offer())
        (bench.line.isHeld, bench.line.state) = (true, answer)
        bench.clock.advance(by: .seconds(3))
        #expect(await eventually { bench.line.isAwaited })
        bench.connection.cancel()
        #expect(await eventually { bench.line.removed == [.made("a")] })
        bench.line.letGo()
        for _ in 0..<50 { await Task.yield() }
        #expect(bench.connection.state == .none && bench.connection.trouble == nil && bench.keeper.kept == nil && bench.clock.sleeping == 0)
    }

    /// The settings are closed a moment after Start was pressed in the chat: it says "Connected", and so it has to be.
    @Test(arguments: [true, false]) func leftItAsksOnceMore(isTaken: Bool) async {
        let bench = Bench()
        #expect(await bench.offer())
        if isTaken { bench.line.state = .success(.connected(name: nil)) }
        bench.line.isHeld = true
        bench.connection.leave()
        #expect(bench.connection.state == .checking)
        #expect(await eventually { bench.line.isAwaited })
        bench.connection.leave()
        bench.connection.connect()
        bench.connection.cancel()
        #expect(bench.connection.state == .checking, "one thing after the other")
        bench.line.letGo()
        #expect(await eventually { bench.connection.state == (isTaken ? .connected(name: nil) : .none) })
        #expect(await eventually { bench.line.removed == (isTaken ? [] : [.made("a")]) } && bench.line.states == 1 && bench.connection.trouble == nil && (bench.keeper.kept != nil) == isTaken)
    }

    @Test(arguments: [true, false]) func afterAQuarterOfAnHourItIsOver(isTaken: Bool) async {
        let bench = Bench()
        #expect(await bench.offer())
        bench.clock.advance(by: .seconds(15 * 60 - 1))
        #expect(await eventually { bench.line.states == 1 && bench.clock.sleeping == 1 })
        #expect(bench.connection.state == .offered(FakeLine.link))
        bench.line.isHeld = true
        bench.clock.advance(by: .seconds(3))
        #expect(await eventually { bench.line.isAwaited })
        bench.line.state = isTaken ? .success(.connected(name: "Anna")) : .success(.waiting)
        bench.line.letGo()
        #expect(await eventually { bench.connection.state == (isTaken ? .connected(name: "Anna") : .none) })
        #expect(bench.connection.trouble == (isTaken ? nil : .tooOld))
        #expect(await eventually { bench.line.removed == (isTaken ? [] : [.made("a")]) } && bench.clock.sleeping == 0)
    }

    @Test func whatCannotBeKeptIsNotConnected() async {
        let bench = Bench()
        bench.keeper.fails = true
        #expect(await bench.offer())
        bench.line.state = .success(.connected(name: "Anna"))
        #expect(await bench.look())
        #expect(await eventually { bench.connection.state == .none && bench.connection.trouble == .notKept && bench.line.removed == [.made("a")] } && bench.connection.secret == nil)
    }

    /// The fake relay that is asked to remove it may as well be one that nobody can reach: nobody waits for its answer.
    @Test func disconnectedItIsOverAtOnceAlsoOffline() async {
        let bench = Bench(anna)
        await bench.connection.load(isExpected: true)
        bench.line.isHeld = true
        bench.connection.disconnect()
        #expect(bench.connection.state == .none && bench.connection.secret == nil && bench.connection.trouble == nil && bench.changes == [.found, .ended])
        #expect(await eventually { bench.keeper.kept == nil && bench.line.removed == [anna.secret] })
        bench.connection.disconnect()
        bench.line.letGo()
        for _ in 0..<50 { await Task.yield() }
        #expect(bench.line.removed.count == 1 && bench.changes.count == 2)
    }

    @Test func lostItKnowsWhyAndAsksNobody() async {
        let bench = Bench(anna)
        await bench.connection.load(isExpected: true)
        bench.connection.lose(.blocked)
        #expect(bench.connection.state == .none && bench.connection.trouble == .blocked && bench.connection.secret == nil)
        #expect(await eventually { bench.keeper.kept == nil } && bench.line.asked == [])
    }

    @Test func theRealClockWorks() async throws {
        let pace = PhoneConnection.Pace(), before = pace.now()
        try await pace.sleep(.milliseconds(5))
        #expect(pace.now() - before >= .milliseconds(5))
    }
}
