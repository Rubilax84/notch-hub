@testable import NotchShell
import SwiftUI
import Testing

struct NoveltyTests {
    private let start = SuspendingClock.now
    private final class Kept { var all: [[String]] = [] }

    private func waits(_ name: String = "a", since: Double? = 1) -> Happening { Happening(name, time: since.map { .began($0) }, .waiting, .orange) }
    private func failed(_ name: String = "a", moved: Double?) -> Happening { Happening(name, time: moved.map { .moved($0) }, .failure, .red) }

    @Test func whatHappensIsNewOnce() {
        var novelty = Novelty()
        #expect(novelty.take([], isSeen: false, at: start) == nil)
        #expect(novelty.take([waits()], isSeen: false, at: start) == waits())
        #expect(novelty.take([waits()], isSeen: false, at: start + .seconds(1)) == nil, "told again")
        #expect(novelty.take([waits()], isSeen: false, at: start + .seconds(90_000)) == nil, "however long it is so")
        #expect(novelty.take([waits(), waits("b")], isSeen: false, at: start) == waits("b"))
    }

    @Test func theSameThingCanHappenAgain() {
        var novelty = Novelty()
        _ = novelty.take([waits(since: 1)], isSeen: false, at: start)
        #expect(novelty.take([waits(since: 2)], isSeen: false, at: start) == waits(since: 2), "nobody has seen it otherwise in between")
        _ = novelty.take([], isSeen: false, at: start)
        #expect(novelty.take([waits(since: 3)], isSeen: false, at: start) == waits(since: 3))
    }

    @Test func aBuildThatMovesWhileItHasFailedIsTheSame() {
        var novelty = Novelty()
        _ = novelty.take([failed(moved: 1)], isSeen: false, at: start)
        #expect(novelty.take([failed(moved: 2)], isSeen: false, at: start) == nil)
        _ = novelty.take([], isSeen: false, at: start)
        #expect(novelty.take([failed(moved: 2)], isSeen: false, at: start) == nil, "only out of reach for a moment")
        _ = novelty.take([], isSeen: false, at: start)
        #expect(novelty.take([failed(moved: 3)], isSeen: false, at: start) == failed(moved: 3), "it ran and has failed again")
    }

    @Test(arguments: [(599, false), (600, true)]) func whatWasGoneForLongIsNew(seconds: Int, isNew: Bool) {
        var novelty = Novelty()
        _ = novelty.take([waits(since: nil)], isSeen: false, at: start - .seconds(5000))
        _ = novelty.take([], isSeen: false, at: start)
        _ = novelty.take([], isSeen: false, at: start + .seconds(300)) // gone since the first time
        #expect((novelty.take([waits(since: nil)], isSeen: false, at: start + .seconds(seconds)) != nil) == isNew)
    }

    @Test func aNewStartTellsNothingAgain() {
        let kept = Kept()
        var first = Novelty([], keep: { kept.all.append($0) }, now: start)
        _ = first.take([waits("Checkout tests"), failed("b", moved: 1)], isSeen: false, at: start)
        _ = first.take([waits("Checkout tests"), failed("b", moved: 2)], isSeen: false, at: start)
        #expect(kept.all.map(\.count) == [2] && kept.all.joined().allSatisfy { !$0.contains("Checkout") }, "kept only when it is other, and without names")
        var second = Novelty(kept.all[0], keep: { kept.all.append($0) }, now: start)
        #expect(second.take([], isSeen: false, at: start + .seconds(5)) == nil && kept.all.count == 1, "the modules have not looked yet")
        #expect(second.take([waits("Checkout tests", since: 7)], isSeen: false, at: start + .seconds(9)) == nil, "its time may be counted anew")
        #expect(second.take([waits("Checkout tests", since: 8)], isSeen: false, at: start + .seconds(9)) != nil, "from here on it is as ever")
        #expect(second.take([waits("Checkout tests", since: 8), failed("b", moved: 9)], isSeen: false, at: start + .seconds(700)) != nil, "too long ago")
    }

    @Test func whatIsSeenInTheHubIsNotNewAfterwards() {
        var novelty = Novelty()
        #expect(novelty.take([waits()], isSeen: true, at: start) == nil)
        #expect(novelty.take([waits()], isSeen: false, at: start) == nil)
    }

    @Test func ofSeveralTheMostImportantIsTold() {
        let all = [Happening("n", .news, .green), Happening("w", .warning, .yellow), Happening("f", .failure, .red), Happening("a", .waiting, .orange), Happening("b", .waiting, .orange)]
        for count in 1...5 {
            var novelty = Novelty()
            #expect(novelty.take(Array(all.prefix(count)), isSeen: false, at: start)?.what == ["n", "w", "f", "a", "a"][count - 1])
        }
        #expect(all.map(\.weight.lasts) == [false, false, true, true, true] && [Happening]().foremost == nil)
    }

    @Test func oneThatIsToldTwiceAtOnceDoesNotGoOnBeingNew() {
        var novelty = Novelty()
        let twice = [waits(since: 1), waits(since: 2)]
        #expect(novelty.take(twice, isSeen: false, at: start) != nil && novelty.take(twice, isSeen: false, at: start) == nil)
    }
}
