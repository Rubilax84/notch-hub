import LoadCore
import Testing

struct LoadLevelTests {
    @Test func eachFigureHasItsOwnSteps() {
        #expect([0, 0.694, 0.695, 0.844, 0.845, 0.944, 0.945, 1].map(LoadLevel.init(use:)) == [.usual, .usual, .raised, .raised, .high, .high, .extreme, .extreme], "as it is rounded on the screen")
        #expect([74, 89.4, 89.5, 96.4, 96.5, 102.4, 102.5].map { LoadLevel(Temperature(celsius: $0, place: .processor)) } == [.usual, .usual, .raised, .raised, .high, .high, .extreme])
        #expect(LoadLevel(Temperature(celsius: 80, place: .processor, slowsDown: true)) == .extreme)
        #expect([MemoryPressure.normal, .short, .critical].map { LoadLevel($0) } == [.usual, .raised, .extreme])
        #expect(LoadLevel.allCases == LoadLevel.allCases.sorted())
    }
}

struct LevelGaugeTests {
    private let start = SuspendingClock.now

    /// The level after each figure, one every two seconds.
    private func levels(_ uses: [Double]) -> [LoadLevel] {
        var gauge = LevelGauge()
        return uses.enumerated().map { place, use in
            gauge.take(use, at: start + .seconds(place * 2))
            return gauge.level
        }
    }

    @Test func aLevelIsToldAfterTwentySecondsAndNoSooner() {
        #expect(levels(Array(repeating: 0.8, count: 11)) == Array(repeating: .usual, count: 10) + [.raised])
        #expect(levels(Array(repeating: 0.69, count: 30)).allSatisfy { $0 == .usual })
    }

    @Test func aShortBurstSaysNothingAndAShortPauseChangesNothing() {
        #expect(levels(Array(repeating: 1, count: 8) + Array(repeating: 0.1, count: 20)).allSatisfy { $0 == .usual })
        #expect(levels(Array(repeating: 1, count: 8) + Array(repeating: 0.1, count: 8) + Array(repeating: 1, count: 5)).allSatisfy { $0 == .usual }, "two bursts are not one")
        #expect(levels([1, 1, 1, 1, 0.3, 1, 1, 1, 1, 0.3, 1]).last == .raised, "a build takes breath")
        #expect(levels(Array(repeating: 0.8, count: 11) + Array(repeating: 0.1, count: 5) + Array(repeating: 0.8, count: 12)).suffix(18).allSatisfy { $0 == .raised })
    }

    @Test func onlyWhatWasReachedAllTheTimeIsTold() {
        let climbing = levels(Array(repeating: 0.75, count: 5) + Array(repeating: 1, count: 20))
        #expect(climbing[10] == .raised && climbing.last == .extreme, "first the lower one, and the higher when that has lasted")
        #expect(climbing[15] == .raised)
    }

    @Test func goesDownAsPatiently() {
        let down = levels(Array(repeating: 1, count: 11) + Array(repeating: 0.75, count: 12) + Array(repeating: 0, count: 14))
        #expect(down[10] == .extreme && down[20] == .extreme && down[22] == .raised)
        #expect(down[31] == .raised && down.last == .usual)
        #expect(levels(Array(repeating: 1, count: 11) + Array(repeating: 0.75, count: 5) + Array(repeating: 0, count: 8)).last == .raised, "not lower than it was all the time")
        let over = levels(Array(repeating: 1, count: 11) + Array(repeating: 0.2, count: 12))
        #expect(over[20] == .extreme && over[21] == .raised && over[22] == .usual, "it does not go down step by step, twenty seconds each")
    }

    @Test func upOneMomentAndDownTheNextStartsAnew() {
        var gauge = LevelGauge()
        for second in 0...10 { gauge.take(0.8, at: start + .seconds(second * 2)) } // raised at 20
        for second in 11...18 { gauge.take(1, at: start + .seconds(second * 2)) } // on its way up since 26
        for second in 19...21 { gauge.take(0, at: start + .seconds(second * 2)) }
        gauge.take(0, at: start + .seconds(46))
        #expect(gauge.level == .raised, "below since 38, and what was above before does not count")
        gauge.take(0, at: start + .seconds(60))
        #expect(gauge.level == .usual)
    }
}
