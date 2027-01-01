@testable import NotchShell
import SwiftUI
import Testing

/// What the light is for.
private extension Novelty {
    mutating func lit(_ all: [Happening], isSeen: Bool, at now: Instant) -> Happening? { take(all, isSeen: isSeen, at: now).toShow }
}

struct NoveltyTests {
    private let start = SuspendingClock.now
    private final class Kept { var all: [[String]] = [] }

    private func waits(_ name: String = "a", since: Double? = 1) -> Happening { Happening(name, time: since.map { .began($0) }, .waiting, .orange) }
    private func failed(_ name: String = "a", moved: Double?) -> Happening { Happening(name, time: moved.map { .moved($0) }, .failure, .red) }

    @Test func whatHappensIsNewOnce() {
        var novelty = Novelty()
        #expect(novelty.lit([], isSeen: false, at: start) == nil)
        #expect(novelty.lit([waits()], isSeen: false, at: start) == waits())
        #expect(novelty.lit([waits()], isSeen: false, at: start + .seconds(1)) == nil, "told again")
        #expect(novelty.lit([waits()], isSeen: false, at: start + .seconds(90_000)) == nil, "however long it is so")
        #expect(novelty.lit([waits(), waits("b")], isSeen: false, at: start) == waits("b"))
    }

    @Test func theSameThingCanHappenAgain() {
        var novelty = Novelty()
        _ = novelty.lit([waits(since: 1)], isSeen: false, at: start)
        #expect(novelty.lit([waits(since: 2)], isSeen: false, at: start) == waits(since: 2), "nobody has seen it otherwise in between")
        _ = novelty.lit([], isSeen: false, at: start)
        #expect(novelty.lit([waits(since: 3)], isSeen: false, at: start) == waits(since: 3))
    }

    @Test func aBuildThatMovesWhileItHasFailedIsTheSame() {
        var novelty = Novelty()
        _ = novelty.lit([failed(moved: 1)], isSeen: false, at: start)
        #expect(novelty.lit([failed(moved: 2)], isSeen: false, at: start) == nil)
        _ = novelty.lit([], isSeen: false, at: start)
        #expect(novelty.lit([failed(moved: 2)], isSeen: false, at: start) == nil, "only out of reach for a moment")
        _ = novelty.lit([], isSeen: false, at: start)
        #expect(novelty.lit([failed(moved: 3)], isSeen: false, at: start) == failed(moved: 3), "it ran and has failed again")
    }

    /// A session on a server waits all the while.
    @Test(arguments: [(0.49, false), (-0.49, false), (0.5, true), (-0.5, true)]) func aLostConnectionMakesNothingNew(shift: Double, isNew: Bool) {
        var novelty = Novelty()
        _ = novelty.lit([waits(since: 100)], isSeen: false, at: start)
        #expect(novelty.lit([waits(since: 100.1)], isSeen: false, at: start) != nil, "it was there all the time, so this is another one")
        _ = novelty.lit([], isSeen: false, at: start)
        #expect((novelty.lit([waits(since: 100.1 + shift)], isSeen: false, at: start + .seconds(3)) != nil) == isNew)
        _ = novelty.lit([], isSeen: false, at: start)
        #expect(novelty.lit([waits(since: nil)], isSeen: false, at: start + .seconds(3)) != nil, "nobody tells when")
    }

    @Test(arguments: [(599, false), (600, true)]) func whatWasGoneForLongIsNew(seconds: Int, isNew: Bool) {
        var novelty = Novelty()
        _ = novelty.lit([waits(since: nil)], isSeen: false, at: start - .seconds(5000))
        _ = novelty.lit([], isSeen: false, at: start)
        _ = novelty.lit([], isSeen: false, at: start + .seconds(300)) // gone since the first time
        #expect((novelty.lit([waits(since: nil)], isSeen: false, at: start + .seconds(seconds)) != nil) == isNew)
    }

    @Test func aNewStartTellsNothingAgain() {
        let kept = Kept()
        var first = Novelty([], keep: { kept.all.append($0) }, now: start)
        _ = first.lit([waits("Checkout tests"), failed("b", moved: 1)], isSeen: false, at: start)
        _ = first.lit([waits("Checkout tests"), failed("b", moved: 2)], isSeen: false, at: start)
        #expect(kept.all.map(\.count) == [2] && kept.all.joined().allSatisfy { !$0.contains("Checkout") }, "kept only when it is other, and without names")
        var second = Novelty(kept.all[0], keep: { kept.all.append($0) }, now: start)
        #expect(second.lit([], isSeen: false, at: start + .seconds(5)) == nil && kept.all.count == 1, "the modules have not looked yet")
        #expect(second.lit([waits("Checkout tests", since: 7)], isSeen: false, at: start + .seconds(9)) == nil, "its time may be counted anew")
        #expect(second.lit([waits("Checkout tests", since: 8)], isSeen: false, at: start + .seconds(9)) != nil, "from here on it is as ever")
        #expect(second.lit([waits("Checkout tests", since: 8), failed("b", moved: 9)], isSeen: false, at: start + .seconds(700)) != nil, "too long ago")
    }

    @Test func whatIsSeenInTheHubIsNotNewAfterwards() {
        var novelty = Novelty()
        #expect(novelty.lit([waits()], isSeen: true, at: start) == nil)
        #expect(novelty.lit([waits()], isSeen: false, at: start) == nil)
    }

    /// The voice hears of each, and decides by itself what an open hub means to it.
    @Test func allThatIsNewIsTold() {
        var novelty = Novelty()
        let first = novelty.take([waits(), failed("b", moved: 1)], isSeen: true, at: start)
        #expect(first.all == [waits(), failed("b", moved: 1)] && first.isSeen && first.toShow == nil)
        let second = novelty.take([waits(), failed("c", moved: 1), waits("d")], isSeen: false, at: start)
        #expect(second.all == [failed("c", moved: 1), waits("d")] && !second.isSeen && second.toShow == waits("d"))
    }

    @Test func ofSeveralTheMostImportantIsTold() {
        let all = [Happening("n", .news, .green), Happening("w", .warning, .yellow), Happening("f", .failure, .red), Happening("a", .waiting, .orange), Happening("b", .waiting, .orange)]
        for count in 1...5 {
            var novelty = Novelty()
            #expect(novelty.lit(Array(all.prefix(count)), isSeen: false, at: start)?.what == ["n", "w", "f", "a", "a"][count - 1])
        }
        #expect(all.map(\.weight.lasts) == [false, false, true, true, true] && [Happening]().foremost == nil)
    }

    @Test func oneThatIsToldTwiceAtOnceDoesNotGoOnBeingNew() {
        var novelty = Novelty()
        let twice = [waits(since: 1), waits(since: 2)]
        #expect(novelty.lit(twice, isSeen: false, at: start) != nil && novelty.lit(twice, isSeen: false, at: start) == nil)
    }
}
