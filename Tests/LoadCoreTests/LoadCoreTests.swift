@testable import LoadCore
import Testing

struct FigureTests {
    @Test func onlyAKnownOneHasAValue() {
        #expect(Figure.known(1).value == 1)
        #expect(Figure<Int>.pending.value == nil && Figure<Int>.missing.value == nil)
    }

    @Test func whatIsNotToldYetIsWhatWasToldLast() {
        #expect(Figure<Int>.pending.filled(from: .known(1)) == .known(1) && Figure.known(2).filled(from: .known(1)) == .known(2))
        #expect(Figure<Int>.missing.filled(from: .known(1)) == .missing, "it is not told any more")
        #expect(Figure<Int>.pending.filled(from: .missing) == .pending && Figure<Int>.pending.filled(from: .pending) == .pending)

        func sample(_ use: Figure<Double>, isKnown: Bool) -> LoadSample {
            var sample = LoadSample(), kind = CoreKind(name: "Super", count: 4)
            sample.power = isKnown ? .known(ChipPower(processor: 1)) : .pending
            (sample.macPower, sample.processor, sample.graphics) = (use, use, use)
            sample.temperature = isKnown ? .known(Temperature(celsius: 50, place: .processor)) : .pending
            sample.memory = isKnown ? .known(Memory(used: 1, total: 2)) : .pending
            sample.fans = isKnown ? .known([Fan(turns: 1)]) : .pending
            sample.jobs = isKnown ? .known([]) : .pending
            sample.memoryHolder = isKnown ? .known(MemoryHolder(name: "node", bytes: 1)) : .pending
            (kind.use, kind.frequency) = (use, use)
            sample.cores = [kind]
            return sample
        }
        let last = sample(.known(0.5), isKnown: true)
        #expect(sample(.pending, isKnown: false).filled(from: last) == last)
        #expect(sample(.known(0.7), isKnown: true).filled(from: last) == sample(.known(0.7), isKnown: true))
        #expect(LoadSample().filled(from: last) == LoadSample())
        var other = sample(.pending, isKnown: false)
        other.cores = [CoreKind(name: "Efficiency", count: 6)]
        #expect(other.filled(from: last).cores == other.cores, "each kind has its own")
    }

    @Test func thePowerOfTheChipNeedsItsProcessor() {
        #expect(ChipPower(processor: 5, graphics: 2, neuralEngine: 1, memory: 9).total == 8)
        #expect(ChipPower(processor: 5).total == 5)
        #expect(ChipPower(graphics: 2, neuralEngine: 1).total == nil)
    }
}

struct StrainSignsTests {
    @Test func aStrainIsWhatSlowsTheMacDown() {
        #expect(StrainSigns().strains.isEmpty && StrainSigns(heat: .fair).strains.isEmpty && StrainSigns(load: 2.49).strains.isEmpty)
        #expect(StrainSigns(heat: .serious).strains == [.heat])
        #expect(StrainSigns(memory: .short).strains == [.memory])
        #expect(StrainSigns(memory: .critical).strains == [.memoryOut])
        #expect(StrainSigns(load: 2.5).strains == [.work])
        #expect(StrainSigns(heat: .serious, memory: .short, load: 9).strains == [.heat, .memory, .work])
    }

    @Test func workIsSuspectedLongBeforeItIsTooMuch() {
        #expect(!StrainSigns().suggestWork && !StrainSigns(load: 0.49).suggestWork)
        #expect(StrainSigns(load: 0.5).suggestWork && StrainSigns(heat: .fair).suggestWork && StrainSigns(memory: .short).suggestWork && StrainSigns(memory: .critical).suggestWork)
    }
}

struct StrainGaugeTests {
    private let start = SuspendingClock.now
    private func at(_ seconds: Double) -> SuspendingClock.Instant { start + .seconds(seconds) }

    /// What is shown after each piece of news, given with its second.
    private func shown(_ news: [(Double, Set<Strain>?)]) -> [Strain?] {
        var gauge = StrainGauge()
        return news.map { second, strains in
            if let strains { gauge.take(strains, at: at(second)) } else { gauge.look(at: at(second)) }
            return gauge.shown
        }
    }

    @Test func isShownAfterTwentySecondsAndNoSooner() {
        #expect(shown([(0, [.work]), (19.9, nil), (20, nil)]) == [nil, nil, .work])
        #expect(shown([(0, []), (100, nil)]) == [nil, nil])
        var gauge = StrainGauge()
        #expect(gauge.due == nil)
        gauge.take([.heat], at: at(3))
        #expect(gauge.due == at(23))
        gauge.take([.heat], at: at(9))
        #expect(gauge.due == at(23), "the same news again does not start it anew")
        gauge.look(at: at(23))
        #expect(gauge.due == nil, "there is nothing to wait for while all is as shown")
    }

    @Test func aShortStrainIsNotShown() {
        #expect(shown([(0, [.work]), (15, []), (20, nil), (30, [.work]), (49, nil), (50, nil)]) == [nil, nil, nil, nil, nil, .work])
    }

    @Test func goesAfterTwentyCalmSecondsAndNotForAMomentOfCalm() {
        #expect(shown([(0, [.work]), (20, nil), (30, []), (49, nil), (49.5, [.work]), (51, nil), (60, []), (79, nil), (80, nil)])
            == [nil, .work, .work, .work, .work, .work, .work, .work, nil])
    }

    @Test func newsThatComesLateCountsFromWhatWasDue() {
        #expect(shown([(0, [.work]), (25, []), (44, nil), (45, nil)]) == [nil, .work, .work, nil])
    }

    @Test func theWorstReasonIsNamedAndStaysUntilItIsOver() {
        #expect(shown([(0, [.work]), (10, [.work, .memory]), (20, nil)]) == [nil, nil, .memory])
        #expect(shown([(0, [.work]), (20, nil), (21, [.work, .heat]), (22, [.heat]), (23, [.heat, .memory])]) == [nil, .work, .work, .heat, .heat])
        #expect(shown([(0, [.work]), (20, nil), (21, [.memory, .heat])]) == [nil, .work, .heat])
    }
}

struct LastMinuteTests {
    private let start = ContinuousClock.now

    private func lines(_ seconds: [Double]) -> [[Double]] {
        var minute = LastMinute()
        for second in seconds { minute.add(second / 100, at: start + .seconds(second)) }
        return minute.lines.map { $0.map { ($0.place * 60).rounded() } }
    }

    @Test func theLastPointStandsAtTheEnd() {
        #expect(LastMinute().lines.isEmpty)
        #expect(lines([0]) == [[60]])
        #expect(lines([0, 1, 2]) == [[58, 59, 60]])
    }

    @Test func forgetsWhatIsOlderThanAMinute() {
        #expect(lines([0, 1, 2, 61]) == [[0, 1], [60]])
        #expect(lines([0, 61]) == [[60]])
    }

    /// As at the right edge, where it ends exactly.
    @Test func theLineComesInAtTheLeftEdge() {
        #expect(lines(Array(stride(from: 0, through: 61, by: 2)) + [61]).first?.prefix(3) == [-1, 1, 3])
        #expect(lines(Array(stride(from: 0, through: 66, by: 2))).first?.prefix(2) == [0, 2]) // a point stands on the edge itself
        #expect(lines([0, 5.5, 62]) == [[4], [60]]) // no line goes on from the one before
        #expect(lines([0, 2, 62.5]) == [[60]])
    }

    @Test func whereNobodyLookedThereIsAGap() {
        #expect(lines([0, 5, 10.1, 12]) == [[48, 53], [58, 60]])
    }

    /// Not the clock that stands still meanwhile, by which yesterday's last point would lie beside today's first.
    @Test func timeAsleepCounts() {
        #expect(LastMinute.Instant.self == ContinuousClock.Instant.self)
        #expect(lines([0, 2, 8 * 3600, 8 * 3600 + 2]) == [[58, 60]])
    }

    @Test func tellsWhenAPointIsLate() {
        var minute = LastMinute()
        #expect(minute.isLate(at: start))
        minute.add(0.5, at: start)
        #expect(!minute.isLate(at: start + .seconds(2)) && minute.isLate(at: start + .seconds(3)))
    }

    @Test func aJobIsNamedOnOneLineWithAllItsSigns() {
        let job = Job(id: .init(process: 1, start: 1), name: "safe\u{202E}gnp\nx", project: "a\u{2800}", share: 1)
        #expect(job.name == "safe⟨U+202E⟩gnp⟨U+000A⟩x" && job.project == "a⟨U+2800⟩")
        #expect(Job(id: job.id, name: "swift", share: 1).project == nil)
    }

    @Test func keepsTheFigures() {
        var minute = LastMinute()
        minute.add(0.25, at: start)
        #expect(minute.lines == [[.init(place: 1, use: 0.25)]])
    }
}
