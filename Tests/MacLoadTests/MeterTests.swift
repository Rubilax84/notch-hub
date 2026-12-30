import Foundation
import LoadCore
@testable import MacLoad
import Testing

/// Gives out what it was given, one after the other.
final class Script<Value> {
    private var values: [Value]
    init(_ values: [Value]) { self.values = values }
    func next() -> Value { values.count > 1 ? values.removeFirst() : values[0] }
}

extension Instrument {
    /// The samples at these seconds.
    mutating func samples(at times: [Double], after prepare: (inout LoadSample) -> Void = { _ in }) -> [LoadSample] {
        times.map { time in
            var sample = LoadSample()
            prepare(&sample)
            read(into: &sample, at: time)
            return sample
        }
    }
}

struct CoreMeterTests {
    private let kinds = [CoreLayout.Kind(name: "Super", letter: "P", cores: [1]), .init(name: "Efficiency", letter: "E", cores: [0])]

    private func meter(_ ticks: [[(UInt64, UInt64)]?], kinds: [CoreLayout.Kind]? = nil) -> CoreMeter {
        let script = Script(ticks.map { $0.map { $0.map { CoreTicks(busy: $0.0, idle: $0.1) } } })
        return CoreMeter(kinds: kinds ?? self.kinds, ticks: script.next)
    }

    @Test func useIsTheBusyPartOfTheTimeBetweenTwoSamples() {
        var meter = meter([[(100, 900), (0, 0)], [(150, 950), (100, 0)]])
        let samples = meter.samples(at: [0, 1])
        #expect(samples[0].processor == .pending && samples[0].cores.map(\.use) == [.pending, .pending])
        #expect(samples[1].processor == .known(0.75))
        #expect(samples[1].cores.map(\.name) == ["Super", "Efficiency"] && samples[1].cores.map(\.use) == [.known(1), .known(0.5)])
    }

    @Test func aCounterThatStartsAnewWaitsForTheNextSample() {
        var fresh = meter([[(100, 900), (50, 50)], [(3, 950), (60, 60)], [(4, 953), (61, 61)]])
        let samples = fresh.samples(at: [0, 1, 2])
        #expect(samples[1].processor == .pending && samples[1].cores.map(\.use) == [.known(0.5), .pending])
        #expect(samples[2].cores.map(\.use) == [.known(0.5), .known(0.25)])
        var idle = meter([[(1, 900), (1, 1)], [(1, 5), (1, 1)]]) // the other counter; and nothing counted at all
        #expect(idle.samples(at: [0, 1])[1].cores.map(\.use) == [.pending, .pending])
    }

    @Test func samplesThatLieFarApartAreNoFigure() {
        var meter = meter([[(0, 0), (0, 0)], [(1, 1), (1, 1)], [(2, 2), (2, 2)]])
        #expect(meter.samples(at: [0, 5.1, 10.1]).map(\.processor) == [.pending, .pending, .known(0.5)])
    }

    @Test func withoutItsSourceOrWithOtherCoresItTellsNothing() {
        var silent = meter([nil])
        #expect(silent.samples(at: [0]) == [LoadSample()])
        var empty = meter([[]])
        #expect(empty.samples(at: [0]) == [LoadSample()])
        var broken = meter([[(0, 0), (0, 0)], nil, [(1, 1), (1, 1)]])
        #expect(broken.samples(at: [0, 1, 2]).map(\.processor) == [.pending, .missing, .pending])
        var fewer = meter([[(0, 0), (0, 0)], [(1, 1)]])
        let sample = fewer.samples(at: [0, 1])[1]
        #expect(sample.processor == .pending && sample.cores.map(\.name) == ["Efficiency"])
    }

    @Test func theKindsAreTakenFromTheChip() {
        let names = [("Super", 1), ("Efficiency", 2)].map { (name: $0.0, count: $0.1) }
        #expect(CoreLayout.kinds(names: names, letters: [0: "E", 1: "E", 2: "P"])
            == [.init(name: "Super", letter: "P", cores: [2]), .init(name: "Efficiency", letter: "E", cores: [0, 1])])
        let pro = [("Super", 1), ("Performance", 1)].map { (name: $0.0, count: $0.1) }
        #expect(CoreLayout.kinds(names: pro, letters: [0: "M", 1: "P"]).map(\.letter) == ["P", "M"])
        #expect(CoreLayout.kinds(names: names, letters: [0: "E", 1: "P", 2: "P"]).isEmpty, "the numbers do not fit")
        #expect(CoreLayout.kinds(names: names, letters: [0: "E", 1: "E", 2: "X"]).isEmpty, "a letter we do not know")
        #expect(CoreLayout.kinds(names: names, letters: [0: "E", 1: "E", 2: "P", 3: "X"]).isEmpty, "one kind more than macOS names")
        #expect(CoreLayout.kinds(names: names, letters: [0: "P"]).isEmpty && CoreLayout.kinds(names: [], letters: [:]).isEmpty)
    }
}

struct ChipMeterTests {
    private let kinds = [CoreLayout.Kind(name: "Super", letter: "P", cores: [0])]

    private func energy(_ name: String, _ value: Int64, _ unit: String = "mJ", at time: Double) -> ChipReport.Energy {
        .init(name: name, unit: unit, value: value, time: time)
    }

    private func powers(_ reports: [[ChipReport.Energy]], at times: [Double]) -> [Figure<ChipPower>] {
        let script = Script(reports.map { ChipReport(energies: $0) })
        var meter = ChipMeter(clocks: ClockTable(steps: []), kinds: kinds, report: script.next)
        return meter.samples(at: times).map(\.power)
    }

    @Test func eachChannelIsReadInItsOwnUnit() {
        let powers = powers([
            [energy("CPU Energy", 1000, at: 1), energy("GPU Energy", 0, "nJ", at: 1), energy("ANE0", 0, "uJ", at: 1), energy("DRAM", 0, " mJ ", at: 1), energy("PCPU", 0, at: 1), energy("DRAMX", 0, at: 1)],
            [energy("CPU Energy", 5000, at: 2), energy("GPU Energy", 2_000_000_000, "nJ", at: 2), energy("ANE0", 3_000_000, "uJ", at: 2), energy("DRAM", 500, " mJ ", at: 2), energy("PCPU", 9000, at: 2), energy("DRAMX", 9000, at: 2)],
        ], at: [1, 2])
        #expect(powers == [.pending, .known(ChipPower(processor: 4, graphics: 2, neuralEngine: 3, memory: 0.5))])
    }

    @Test func aUnitWeDoNotKnowIsLeftOut() {
        #expect(powers([[energy("CPU Energy", 1, "kWh", at: 1)]], at: [1]) == [.missing])
        #expect(powers([[energy("CPU Energy", 0, at: 1), energy("DRAM", 0, "", at: 1)], [energy("CPU Energy", 1000, at: 2), energy("DRAM", 5, "", at: 2)]], at: [1, 2])[1]
            == .known(ChipPower(processor: 1)))
        #expect(energy("a", 7, "µJ", at: 0).joules == 7e-6)
    }

    @Test func thePowerGoesByTheChipsOwnTimes() {
        // Nobody had asked for hours: the first value is as old, and what was used since then is not of this second.
        let powers = powers([[energy("CPU Energy", 0, at: 1)], [energy("CPU Energy", 334_508, at: 9000)], [energy("CPU Energy", 335_508, at: 9000.5)]], at: [8999, 9000, 9001])
        #expect(powers == [.pending, .pending, .known(ChipPower(processor: 2))])
    }

    @Test func aFigureHoldsForAWhileWithoutNews() {
        var counter = EnergyCounter()
        #expect(counter.take(0, writtenAt: 1, readAt: 1) == nil)
        #expect(counter.take(3, writtenAt: 2, readAt: 2) == 3)
        #expect(counter.take(3, writtenAt: 2, readAt: 3) == 3)
        #expect(counter.take(3, writtenAt: 2, readAt: 7.1) == nil)
        #expect(counter.take(9, writtenAt: 5, readAt: 7.2) == 2)
        #expect(counter.take(1, writtenAt: 6, readAt: 8) == nil, "it has started anew, as after sleep")
        #expect(counter.take(2, writtenAt: 7, readAt: 9) == 1)
    }

    /// Seen on macOS 27.3: the counters of the processor stood still for minutes, that of graphics did not.
    @Test func aCounterThatStandsStillIsNotWaitedFor() {
        func both(_ time: Double) -> [ChipReport.Energy] { [energy("CPU Energy", 7000, at: 1), energy("GPU Energy", Int64(time) * 1000, at: time)] }
        #expect(powers([both(50), both(52), both(56)], at: [50, 52, 56]) == [.pending, .pending, .known(ChipPower(graphics: 1))])
        #expect(powers([[energy("CPU Energy", 7, at: 1)], [energy("CPU Energy", 7, at: 1)]], at: [50, 56]) == [.pending, .missing])
        let half = (0...1).map { [energy("DIE_0_CPU Energy", Int64($0) * 1000, at: 50 + Double($0) * 6), energy("DIE_1_CPU Energy", 7, at: 1)] }
        #expect(powers(half, at: [50, 56])[1] == .missing, "half a processor is none")
        let again = [both(50), both(56), [energy("CPU Energy", 9000, at: 57)], [energy("CPU Energy", 12000, at: 58)]]
        #expect(powers(again, at: [50, 56, 57, 58]).last == .known(ChipPower(processor: 3)))
    }

    @Test func bothDiesCountAndOneAloneDoesNot() {
        let first = [energy("DIE_0_CPU Energy", 0, at: 1), energy("DIE_1_CPU Energy", 0, at: 1), energy("DRAM", 0, at: 1)]
        #expect(powers([first, [energy("DIE_0_CPU Energy", 1000, at: 2), energy("DIE_1_CPU Energy", 2000, at: 2), energy("DRAM", 0, at: 2)]], at: [1, 2])[1]
            == .known(ChipPower(processor: 3, memory: 0)))
        #expect(powers([first, [energy("DIE_0_CPU Energy", 1000, at: 2), energy("DIE_1_CPU Energy", 0, at: 1), energy("DRAM", 0, at: 2)]], at: [1, 2])[1] == .pending)
    }

    @Test func graphicsAloneAreToldWithoutAProcessor() {
        #expect(powers([[energy("GPU Energy", 0, at: 1)], [energy("GPU Energy", 1000, at: 2)]], at: [1, 2]) == [.pending, .known(ChipPower(graphics: 1))])
    }

    private func sample(_ reports: [ChipReport?], steps: [[Double]] = [[1e9, 2e9]], at times: [Double] = [0, 1], cores: [String] = ["Super"]) -> [LoadSample] {
        let script = Script(reports)
        var meter = ChipMeter(clocks: ClockTable(steps: steps), kinds: kinds, report: script.next)
        return meter.samples(at: times) { $0.cores = cores.map { CoreKind(name: $0, count: 1) } }
    }

    private func states(_ name: String, _ ticks: [(String, Int64)]) -> ChipReport.States { .init(name: name, ticks: ticks.map { ($0.0, $0.1) }) }
    private func core(_ idle: Int64, _ slow: Int64, _ fast: Int64, name: String = "PCPU0") -> ChipReport.States { states(name, [("IDLE", idle), ("V0P1", slow), ("V1P0", fast)]) }

    @Test func graphicsAreBusyWhenTheyAreNotOff() {
        let samples = sample([ChipReport(states: [states("GPUPH", [("OFF", 0), ("P1", 0)])]), ChipReport(states: [states("GPUPH", [("OFF", 30), ("P1", 10)])])])
        #expect(samples.map(\.graphics) == [.pending, .known(0.25)])
        #expect(samples.map(\.power) == [.missing, .missing])
        for idle in ["IDLE", "DOWN"] {
            #expect(StateChange(states("x", [(idle, 3), ("P1", 1)]), since: [:]).use == .known(0.25))
        }
    }

    @Test func theFrequencyIsTheAverageOfTheWorkingTime() {
        let samples = sample([ChipReport(states: [core(0, 0, 0), core(0, 0, 0, name: "PCPU1"), core(0, 0, 0, name: "ECPU0")]),
                              ChipReport(states: [core(90, 5, 5), core(0, 0, 10, name: "PCPU1"), core(0, 100, 0, name: "ECPU0")])])
        #expect(samples[0].cores[0].frequency == .pending)
        #expect(samples[1].cores[0].frequency == .known(1.75e9))
    }

    @Test func aFrequencyThatCannotBeToldIsNotGuessed() {
        let before = ChipReport(states: [core(0, 0, 0)]), after = ChipReport(states: [core(0, 1, 1)])
        #expect(sample([before, after], steps: [])[1].cores[0].frequency == .missing)
        #expect(sample([before, after], steps: [[1e9, 2e9], [3e9, 4e9]])[1].cores[0].frequency == .missing, "two lists that would fit")
        #expect(sample([before, after], steps: [[1e9]])[1].cores[0].frequency == .missing)
        #expect(sample([before, ChipReport(states: [core(9, 0, 0)])])[1].cores[0].frequency == .pending, "nothing was working")
        #expect(sample([ChipReport(states: [])])[0].cores[0].frequency == .missing, "no such cores")
        #expect(sample([before, after], cores: ["Unknown"])[1].cores[0].frequency == .missing)
        let odd = ChipReport(states: [core(0, 1, 1), states("PCPU1", [("IDLE", 0), ("V0P0", 5)])])
        #expect(sample([ChipReport(states: [core(0, 0, 0), states("PCPU1", [("IDLE", 0), ("V0P0", 0)])]), odd])[1].cores[0].frequency == .pending)
    }

    @Test func aGapOrAFreshStartIsNoFigure() {
        let one = ChipReport(states: [states("GPUPH", [("OFF", 10), ("P1", 10)])]), two = ChipReport(states: [states("GPUPH", [("OFF", 20), ("P1", 20)])])
        #expect(sample([one, two], at: [0, 5.1])[1].graphics == .pending)
        #expect(sample([two, one])[1].graphics == .pending)
        let mixed = ChipReport(states: [states("GPUPH", [("OFF", 90), ("P1", 10)])]) // more of one and less of the other
        #expect(sample([two, mixed])[1].graphics == .pending)
        #expect(sample([one, one])[1].graphics == .pending)
        #expect(sample([nil])[0].graphics == .missing && sample([nil])[0].power == .missing)
    }

    @Test func coresAreKnownByTheirNames() {
        func isFast(_ name: String) -> Bool { StateChange.isCore(name, of: "P") }
        #expect(isFast("PCPU0") && isFast("PCPU12") && isFast("DIE_1_PCPU03"))
        #expect(!isFast("ECPU0") && !isFast("PCPM") && !isFast("PCPU") && !isFast("PCPU0_SRAM") && !isFast("DIE_1_ECPU03"))
    }

    @Test func theClocksComeInHertzOrKilohertz() {
        func table(_ name: String, _ frequencies: [UInt32]) -> [[Double]] {
            ClockTable(properties: [name: frequencies.reduce(into: Data()) { data, value in withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }; data.append(contentsOf: [1, 2, 3, 4]) }]).steps
        }
        #expect(table("voltage-states1-sram", [972_000, 3_048_000]) == [[972e6, 3048e6]])
        #expect(table("voltage-states5-sram", [600_000_000, 3_228_000_000]) == [[600e6, 3228e6]])
        #expect(table("voltage-states1", [972_000]).isEmpty && table("voltage-states1-sram", []).isEmpty && table("voltage-states1-sram", [0]).isEmpty)
        #expect(ClockTable(properties: ["voltage-states1-sram": "text"]).steps.isEmpty)
    }
}

struct SmallMeterTests {
    @Test func theHottestSensorThatMakesSenseIsShown() {
        func temperature(_ values: [Double], slowsDown: Bool = false) -> Figure<Temperature> {
            var meter = HeatMeter(place: .processor, slowsDown: { slowsDown }) { values }
            return meter.samples(at: [0])[0].temperature
        }
        #expect(temperature([61, 74.5, 70]) == .known(Temperature(celsius: 74.5, place: .processor)))
        #expect(temperature([-9201, 40, 65_535, .nan, 0]) == .known(Temperature(celsius: 40, place: .processor)))
        #expect(temperature([80], slowsDown: true) == .known(Temperature(celsius: 80, place: .processor, slowsDown: true)))
        #expect(temperature([-9201, 200]) == .missing && temperature([]) == .missing)
    }

    @Test func efficientCoresAloneDoNotStandForTheProcessor() {
        #expect(HeatMeter.coreKeys(among: ["TB0T", "Te04", "Tg04", "Tp00", "Tp0X"]) == ["Tp00", "Tp0X", "Te04"])
        #expect(HeatMeter.coreKeys(among: ["Te04", "Tf04"]).isEmpty)
    }

    @Test func aMacWithoutAFanHasNoFanMeter() {
        #expect(FanMeter(count: 0) { _ in 1 } == nil)
        func fans(_ speeds: [Double?]) -> Figure<[Fan]> {
            var meter = FanMeter(count: speeds.count, most: { [6550, 0][$0] }) { speeds[$0] }!
            return meter.samples(at: [0])[0].fans
        }
        #expect(fans([0, 2500]) == .known([Fan(turns: 0, most: 6550), Fan(turns: 2500)]), "none turns at most 0 times")
        #expect(fans([2500, nil]) == .missing && fans([2500, 90_000]) == .missing)
    }

    @Test func thePowerOfTheMacIsLeftOutWhenItMakesNoSense() {
        #expect(MacPowerMeter { nil } == nil)
        let script = Script<Double?>([1, 12.5, 5000, nil]) // the first is only tried
        var meter = MacPowerMeter(watts: script.next)!
        #expect(meter.samples(at: [0, 1, 2]).map(\.macPower) == [.known(12.5), .missing, .missing])
    }

    @Test func memoryIsToldOrMissing() {
        var full = MemoryMeter { Memory(used: 1, total: 2) }, none = MemoryMeter { nil }
        #expect(full.samples(at: [0])[0].memory == .known(Memory(used: 1, total: 2)))
        #expect(none.samples(at: [0])[0].memory == .missing)
    }

    @Test func theControllersNumbersAreReadByTheirKind() {
        #expect(SMC.number([0, 0, 0x28, 0x42, 9], type: "flt ") == 42)
        #expect(SMC.number([0, 0, 0xC0, 0x7F], type: "flt ") == nil && SMC.number([0, 0], type: "flt ") == nil)
        #expect(SMC.number([2], type: "ui8 ") == 2 && SMC.number([], type: "ui8 ") == nil)
        #expect(SMC.number([1, 2], type: "sp78") == nil)
    }
}
