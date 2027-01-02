@testable import Core
import Foundation
import Testing
import TestSupport

/// The end of a turn is told a moment later, and all else at once.
struct FreshEndsTests {
    private let start = ContinuousClock.now
    private func session(_ activity: Session.Activity, since: Double, _ name: String = "a", process: Int32 = 1) -> Session {
        Session(id: SessionID(source: .test, value: name), name: name, folder: URL(filePath: "/tmp"), activity: activity, since: Date(timeIntervalSince1970: since), processID: process)
    }

    @Test(arguments: [Session.Activity.working, .background]) func workThatEndsIsToldAsItWasForAMoment(activity: Session.Activity) {
        var ends = FreshEnds<ContinuousClock.Instant>()
        let before = session(activity, since: 1), after = session(.idle, since: 5), due = start + .milliseconds(500)
        #expect(ends.follow([before], at: start) == ([before], nil))
        #expect(ends.follow([after], at: start) == ([before], due))
        #expect(ends.follow([after], at: start + .milliseconds(499)) == ([before], due), "the moment does not begin anew")
        #expect(ends.follow([after], at: due) == ([after], nil))
        #expect(ends.follow([after], at: due + .seconds(1)) == ([after], nil))
    }

    @Test func whateverElseIsToldAtOnce() {
        for (before, after) in [(.waiting, .idle), (.idle, .idle), (.unknown, .idle), (.working, .waiting), (.working, .background), (.working, .unknown), (.idle, .working)] as [(Session.Activity, Session.Activity)] {
            var ends = FreshEnds<ContinuousClock.Instant>()
            _ = ends.follow([session(before, since: 1)], at: start)
            #expect(ends.follow([session(after, since: 5)], at: start) == ([session(after, since: 5)], nil), "\(before) \(after)")
        }
        var ends = FreshEnds<ContinuousClock.Instant>()
        #expect(ends.follow([session(.idle, since: 5)], at: start) == ([session(.idle, since: 5)], nil), "the first look")
    }

    /// A message waited: the next turn begins before the moment is over, and has an end of its own.
    @Test func whoGoesOnWasNotAtRest() {
        var ends = FreshEnds<ContinuousClock.Instant>()
        _ = ends.follow([session(.working, since: 1)], at: start)
        _ = ends.follow([session(.idle, since: 5)], at: start)
        let next = session(.working, since: 6)
        #expect(ends.follow([next], at: start + .milliseconds(100)) == ([next], nil))
        #expect(ends.follow([session(.idle, since: 7)], at: start + .milliseconds(400)) == ([next], start + .milliseconds(900)))
    }

    @Test func eachHasItsOwnMomentAndOneThatIsGoneHasNone() {
        var ends = FreshEnds<ContinuousClock.Instant>()
        let here = session(.working, since: 1), there = session(.working, since: 2, process: 2), other = session(.working, since: 3, "b")
        _ = ends.follow([here, there, other], at: start)
        let ended = session(.idle, since: 5), later = start + .milliseconds(200)
        #expect(ends.follow([ended, there, other], at: start) == ([here, there, other], start + .milliseconds(500)))
        let all = [ended, there, session(.idle, since: 6, "b")]
        #expect(ends.follow(all, at: later) == ([here, there, other], start + .milliseconds(500)), "the first that is over")
        #expect(ends.follow(all, at: start + .milliseconds(500)) == ([ended, there, other], later + .milliseconds(500)))
        #expect(ends.follow([], at: later) == ([], nil))
    }
}

@Suite(.timeLimit(.minutes(1)))
struct SettledEndsTests {
    private func session(_ activity: Session.Activity, since: Double) -> Session {
        Session(id: SessionID(source: .test, value: "a"), name: "a", folder: URL(filePath: "/tmp"), activity: activity, since: Date(timeIntervalSince1970: since), processID: 1)
    }

    private struct Told: SessionSource {
        let source = AgentSource.test
        let stream: AsyncStream<SourceReport>
        func reports() -> AsyncStream<SourceReport> { stream }
    }

    @Test func theEndComesByItselfOnceTheMomentIsOver() async {
        let clock = TestClock(), (stream, source) = AsyncStream.makeStream(of: SourceReport.self)
        let settled = SettledEnds(Told(stream: stream), clock: clock), works = session(.working, since: 1), rests = session(.idle, since: 5)
        #expect(settled.source == .test)
        var reports = settled.reports().makeAsyncIterator()
        source.yield(.sessions([works]))
        #expect(await reports.next() == .sessions([works]) && clock.sleeping == 0, "no timer while nothing ends")
        source.yield(.failing(.unreadable, showing: [rests]))
        #expect(await reports.next() == .failing(.unreadable, showing: [works]), "what else it says stays")
        #expect(await eventually { clock.sleeping == 1 })
        source.yield(.sessions([rests]))
        #expect(await reports.next() == .sessions([works]))
        #expect(await eventually { clock.sleeping == 1 }, "one timer, not two")
        clock.advance(by: .milliseconds(500))
        #expect(await reports.next() == .sessions([rests]))
        #expect(await eventually { clock.sleeping == 0 })
        source.yield(.nothing)
        #expect(await reports.next() == .nothing)
        source.finish()
        #expect(await reports.next() == nil)
    }

    /// The timer had gone off just before another list came: the older one is not told after it.
    @Test func aListThatComesMeanwhileIsTheLast() async {
        let clock = TestClock(hearsCancellation: false), (stream, source) = AsyncStream.makeStream(of: SourceReport.self)
        var reports = SettledEnds(Told(stream: stream), clock: clock).reports().makeAsyncIterator()
        source.yield(.sessions([session(.working, since: 1)]))
        _ = await reports.next()
        source.yield(.sessions([session(.idle, since: 5)]))
        _ = await reports.next()
        #expect(await eventually { clock.sleeping == 1 })
        let next = SourceReport.sessions([session(.working, since: 6)])
        source.yield(next)
        #expect(await reports.next() == next)
        clock.advance(by: .seconds(1))
        source.finish()
        #expect(await reports.next() == nil)
    }

    @Test func aSourceThatEndsIsHeardToItsEnd() async {
        let lists = ListSource(lists: [[session(.working, since: 1)], [session(.idle, since: 5)]])
        var last: SourceReport?
        for await report in SettledEnds(lists).reports() { last = report }
        #expect(last == .sessions([session(.idle, since: 5)]))
    }

    @Test func itsSourceIsLetGoWithItsReader() async {
        let (stream, source) = AsyncStream.makeStream(of: SourceReport.self), (ended, end) = AsyncStream.makeStream(of: Void.self)
        source.onTermination = { _ in end.finish() }
        let reading = Task { for await _ in SettledEnds(Told(stream: stream)).reports() {} }
        source.yield(.nothing)
        reading.cancel()
        for await _ in ended {}
    }
}
