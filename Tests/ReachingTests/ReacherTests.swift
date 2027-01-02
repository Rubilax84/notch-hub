import Foundation
import PhoneWords
import Presence
@testable import Reaching
import Testing
import TestSupport

@MainActor @Suite(.timeLimit(.minutes(1)))
struct ReacherTests {
    @MainActor
    private final class Bench {
        let clock = TestClock(), presence = FakePresence()
        var sent: [String] = [], isSlow = false, isWanted = true, holds = 0
        var answer: CheckedContinuation<Void, Never>?
        private(set) var reacher: Reacher!

        init(told: (SuspendingClock.Instant) -> Told = { _ in Told() }) {
            let time = Reacher.Time(clock) { [weak self] in
                self?.holds += 1
                return { self?.holds -= 1 }
            }
            reacher = Reacher(presence, time: time, told: told(time.now()), isWanted: { [weak self] _ in self?.isWanted == true }) { [weak self] in await self?.send($0) }
            reacher.start()
            reacher.hear(new: [], all: [])
        }

        private func send(_ message: PhoneMessage) async {
            guard case .agent(let agent, _) = message.fact.thing else { return }
            sent.append("\(agent) \(message.more)")
            if isSlow { await withCheckedContinuation { answer = $0 } }
        }

        func tell(_ all: Notice...) { reacher.hear(new: all, all: all) }
        /// Until the time has to go on.
        func waits() async -> Bool { await eventually { clock.sleeping == 1 } }
        func rests() async -> Bool { await eventually { reacher.isResting && clock.sleeping == 0 && holds == 0 } }
    }

    private let claude = Notice(about: "a", PhoneFact(.claude, .waits(nil))), codex = Notice(about: "b", PhoneFact(.codex, .waits(nil)))

    @Test func itSleepsUntilItIsDueAndThenRests() async {
        let bench = Bench()
        #expect(await bench.rests() && bench.presence.onLock != nil && bench.presence.asked == 0)
        bench.presence.isLocked = true
        bench.tell(claude)
        #expect(await bench.waits() && bench.holds == 1)
        bench.clock.advance(by: .seconds(30))
        #expect(await bench.rests() && bench.sent == ["claude 0"] && bench.presence.asked == 1)
    }

    @Test func answeredInTimeNothingIsSentAndNoTimerStays() async {
        let bench = Bench()
        bench.presence.isLocked = true
        bench.tell(claude)
        #expect(await bench.waits())
        bench.clock.advance(by: .seconds(29))
        bench.tell()
        #expect(await bench.rests() && bench.sent == [] && bench.presence.asked == 0)
    }

    @Test func aLockIsHeard() async {
        let bench = Bench()
        bench.tell(claude)
        #expect(await bench.waits())
        bench.clock.advance(by: .seconds(30))
        #expect(await eventually { bench.presence.asked == 1 } && bench.sent == [])
        #expect(await eventually { bench.clock.sleeping == 1 && bench.holds == 0 }, "five minutes may be late, half a minute may not")
        bench.presence.isLocked = true
        bench.presence.onLock?()
        #expect(await eventually { bench.clock.sleeping == 1 && bench.holds == 1 })
        bench.clock.advance(by: .seconds(30))
        #expect(await bench.rests() && bench.sent == ["claude 0"])
    }

    /// The next one is not sent before it is known what became of the first, nor within 10 s of that.
    @Test func whileOneIsSentTheNextWaits() async {
        let bench = Bench()
        (bench.presence.isLocked, bench.isSlow) = (true, true)
        bench.tell(claude)
        #expect(await bench.waits())
        bench.clock.advance(by: .seconds(30))
        #expect(await eventually { bench.answer != nil } && bench.holds == 1)
        bench.reacher.hear(new: [codex], all: [claude, codex])
        bench.clock.advance(by: .seconds(35))
        for _ in 0..<50 { await Task.yield() }
        #expect(bench.sent.count == 1)
        bench.isSlow = false
        bench.answer?.resume()
        #expect(await bench.waits())
        bench.clock.advance(by: .milliseconds(9999))
        for _ in 0..<50 { await Task.yield() }
        #expect(bench.sent.count == 1)
        bench.clock.advance(by: .milliseconds(1))
        #expect(await bench.rests() && bench.sent == ["claude 0", "codex 0"])
    }

    @Test func stoppedItKnowsAndHearsNothing() async {
        let bench = Bench()
        bench.presence.isLocked = true
        bench.tell(claude)
        #expect(await bench.waits())
        bench.reacher.stop()
        #expect(await bench.rests() && bench.presence.onLock == nil)
        bench.clock.advance(by: .seconds(60))
        for _ in 0..<50 { await Task.yield() }
        #expect(bench.sent == [] && bench.presence.asked == 0)
    }

    @Test func whatIsSwitchedOnIsWaitedForAtOnce() async {
        let bench = Bench()
        (bench.isWanted, bench.presence.isLocked) = (false, true)
        bench.tell(claude)
        #expect(await bench.rests())
        bench.isWanted = true
        bench.reacher.chosen()
        #expect(await bench.waits())
        bench.clock.advance(by: .seconds(30))
        #expect(await bench.rests() && bench.sent == ["claude 0"])
    }

    /// Sessions at work change twice a second, and that is no reason to start the timer anew.
    @Test func whatChangesNothingHereCostsNothing() async {
        let bench = Bench()
        bench.tell(claude)
        #expect(await bench.waits())
        let begun = bench.clock.tolerances.count
        for _ in 0..<20 {
            bench.reacher.hear(new: [], all: [claude])
            await Task.yield()
        }
        #expect(bench.clock.tolerances.count == begun)
        bench.reacher.stop()
    }

    /// Told before the Mac was started anew, by a clock that was further on.
    @Test(arguments: [true, false]) func whatWasToldBeforeTheMacWasStartedHoldsNobodyBack(isFromBefore: Bool) async {
        let stopped = Notice(about: "a", PhoneFact(.claude, .failed(.limit)), began: 5)
        let bench = Bench { now in
            var told = Told()
            told.tell(failureOf: "a", .limit, at: isFromBefore ? now + .seconds(9000) : now - .seconds(1))
            return told
        }
        (bench.presence.isLocked, bench.presence.idle) = (true, .seconds(9000))
        bench.tell(stopped)
        #expect(await bench.waits())
        bench.clock.advance(by: .seconds(30))
        #expect(await bench.rests() && bench.sent == (isFromBefore ? ["claude 0"] : []))
    }

    @Test func theRealClockWorks() async {
        let time = Reacher.Time(), before = time.now()
        await time.sleep(before + .milliseconds(5))
        #expect(time.now() - before >= .milliseconds(5))
        Reacher.Time.keepAppNapOff()()
    }
}
