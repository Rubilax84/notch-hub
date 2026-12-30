import Foundation
import LoadCore
@testable import MacLoad
import Synchronization
import Testing
import TestSupport

private struct Stub: Instrument {
    let write: (inout LoadSample) -> Void
    func read(into sample: inout LoadSample, at time: Double) { write(&sample) }
}

/// Counts from any thread.
final class Counter: @unchecked Sendable { // behind the lock
    private let lock = NSLock()
    private var number = 0
    var value: Int { lock.withLock { number } }
    func add(_ step: Int = 1) { lock.withLock { number += step } }
}

private final class Held: Sendable {
    let onEnd: @Sendable () -> Void
    init(onEnd: @escaping @Sendable () -> Void) { self.onEnd = onEnd }
    deinit { onEnd() }
}

struct MacLoadSourceTests {
    @Test func oneMissingInstrumentTakesOnlyItsOwnFigure() {
        var all: [any Instrument] = [Stub { $0.processor = .known(0.5) }, Stub { $0.fans = .known([Fan(turns: 1)]) }]
        #expect(all.sample(at: 0).processor == .known(0.5) && all.sample(at: 0).fans == .known([Fan(turns: 1)]))
        all.removeLast()
        #expect(all.sample(at: 0).processor == .known(0.5) && all.sample(at: 0).fans == .missing)
    }

    @Test func samplesUntilNobodyListensAndLetsGo() async {
        let reads = Counter(), ends = Counter()
        let source = MacLoadSource(pause: .milliseconds(5)) {
            let held = Held { ends.add() }
            return [Stub { _ in withExtendedLifetime(held) { reads.add() } }]
        }
        #expect(reads.value == 0, "nothing is measured before somebody listens")
        var seen = 0
        for await _ in source.samples() {
            seen += 1
            if seen == 3 { break }
        }
        #expect(await eventually { ends.value == 1 })
        let count = reads.value
        try? await Task.sleep(for: .milliseconds(40))
        #expect(count >= 3 && reads.value == count)
    }

    @Test func theUseOfTheProcessorAloneIsToldUntilNobodyListens() async {
        let reads = Counter()
        let source = MacUseSource(source: MacLoadSource(pause: .milliseconds(5)) {
            [Stub { sample in
                reads.add()
                if reads.value > 1 { sample.processor = .known(0.25) } // the first is no change yet
            }]
        })
        for await use in source.uses() {
            #expect(use == 0.25)
            break
        }
        try? await Task.sleep(for: .milliseconds(20))
        let count = reads.value
        try? await Task.sleep(for: .milliseconds(40))
        #expect(count >= 2 && reads.value == count)
        for await use in MacUseSource().uses() {
            #expect((0...1).contains(use), "this Mac")
            break
        }
    }

    @Test func theSecondSampleComesSoonAndTheRestEveryTwoSeconds() async {
        let clock = ContinuousClock(), start = clock.now
        var times: [Duration] = []
        for await _ in MacLoadSource(instruments: { [] }).samples() {
            times.append(clock.now - start)
            if times.count == 3 { break }
        }
        #expect(times[1] - times[0] < .milliseconds(900) && times[2] - times[1] > .milliseconds(1900), "\(times)")
    }

    /// The real Mac under the tests, whatever it is: public figures are there and all others make sense or are missing.
    @Test func thisMacIsReadWithoutNonsense() async throws {
        var samples: [LoadSample] = []
        for await sample in MacLoadSource(pause: .milliseconds(250), instruments: MacLoadSource.ofThisMac).samples() {
            samples.append(sample)
            if samples.count == 8 { break }
        }
        let last = try #require(samples.last)
        #expect(try (0...1).contains(#require(last.processor.value)))
        let memory = try #require(last.memory.value)
        #expect(memory.used > 1 << 28 && memory.used < memory.total && memory.total == ProcessInfo.processInfo.physicalMemory)
        let jobs = try #require(last.jobs.value)
        #expect(jobs.count <= Job.limit && jobs.allSatisfy { !$0.name.isEmpty && !$0.name.contains("/") && $0.share > 0 })
        let holder = try #require(last.memoryHolder.value)
        #expect(holder.bytes > 1 << 20 && holder.bytes < 4 * memory.total && !holder.name.isEmpty && !holder.name.contains("/"))
        #expect(last.cores.allSatisfy { ($0.frequency.value ?? 1e9) > 1e8 && ($0.frequency.value ?? 1e9) < 1e10 })
        #expect((0...300).contains(last.power.value?.total ?? 0) && (0...1).contains(last.graphics.value ?? 0))
        #expect((5...130).contains(last.temperature.value?.celsius ?? 50))
    }
}

struct KeptTests {
    /// `answers` in turn, and how often it was asked.
    private func kept(_ answers: Int?...) -> (Kept<Int>, count: () -> Int) {
        let asked = Mutex(0)
        let kept = Kept<Int> { asked.withLock { asked in defer { asked += 1 }; return answers[asked] } }
        return (kept, { asked.withLock { $0 } })
    }

    @Test func isFoundWhenItIsNeededAndOnlyOnce() {
        let (kept, count) = kept(7, 8)
        #expect(count() == 0)
        #expect(kept.use { $0 } == 7 && kept.use { "\($0)" } == "7")
        #expect(count() == 1)
    }

    @Test func isFoundAnewWhenItIsOfNoUseAnyMore() {
        let (kept, count) = kept(7, 8)
        _ = kept.use { $0 }
        #expect(kept.use { $0 == 7 ? nil : $0 } == 8 && kept.use { $0 } == 8)
        #expect(count() == 2)
    }

    @Test func whatIsNotThereIsLookedForAgain() {
        let (kept, count) = kept(nil, 7)
        #expect(kept.use { $0 } == nil && kept.use { $0 } == 7)
        #expect(count() == 2)
    }
}

/// On this Mac: a virtual one has no such counters.
struct ChannelsTests {
    @Test func servesOneReporterAfterTheOther() throws {
        guard let channels = ChipReporter.Channels(isWanted: { $0 == "GPUPH" }) else { return }
        for _ in 0..<2 { #expect(try #require(ChipReporter(channels)?.read()).states.map(\.name) == ["GPUPH"]) }
    }

    @Test func thoseThatAreGoneAreOfNoUse() throws {
        guard var channels = ChipReporter.Channels(isWanted: { $0 == "GPUPH" }) else { return }
        channels.lose { _ in true }
        #expect(ChipReporter(channels) == nil)
    }

    /// The figures of the lost one would be missing for as long as the app runs.
    @Test func whereOneIsGoneAllAreFoundAnew() throws {
        guard var channels = ChipReporter.Channels(isWanted: { ["GPUPH", "GPU Energy"].contains($0) }), ChipReporter.Channels.list(in: channels.all).count > 1 else { return }
        #expect(ChipReporter(channels) != nil)
        channels.lose { $0 == 0 }
        #expect(ChipReporter(channels) == nil)
    }
}

private extension ChipReporter.Channels {
    /// As if the driver had been started anew: its channels are another's now.
    mutating func lose(_ isLost: (Int) -> Bool) {
        let all = NSMutableDictionary(dictionary: self.all as NSDictionary)
        all[Self.key] = (all[Self.key] as? [NSDictionary] ?? []).enumerated().map { index, channel in
            guard isLost(index) else { return channel }
            let channel = NSMutableDictionary(dictionary: channel)
            channel["DriverID"] = 1
            return channel
        }
        self.all = all
    }
}

/// Each private library as it would be after an update of macOS: gone, or without its functions.
struct WithoutPrivateSourcesTests {
    private static let gone = "/usr/lib/none.dylib", another = "/usr/lib/libz.dylib"

    @Test(arguments: [gone, another]) func nothingIsThereAndNothingBreaks(library: String) {
        #expect(ChipReporter(library: library) { _ in true } == nil)
        #expect(HeatSensors(library: library) == nil)
    }

    @Test func aChipWithNothingWeKnowHasNoReport() { #expect(ChipReporter { _ in false } == nil) }

    @Test func processesAreToldWithoutTheirApps() throws {
        let facts = try #require(ProcessList(library: Self.gone).read())
        #expect(!facts.isEmpty && facts.allSatisfy { $0.owner == nil })
    }

    @Test func aMacWithoutTheControllerHasNone() {
        #expect(SMC(service: "NoSuchService") == nil)
        #expect(HeatMeter(smc: nil) == nil || HeatSensors() != nil)
        if let meter = HeatMeter(smc: nil) {
            var meter = meter
            #expect(meter.samples(at: [0])[0].temperature.value.map { $0.place == .hottestSensor } ?? true)
        }
        if let smc = SMC() { #expect(smc.number("zzzz") == nil && smc.number("zzzz") == nil) }
    }
}

struct ProcessListTests {
    @Test func findsThisProcessWithItsTimeAndItsFolder() throws {
        let me = getpid()
        let facts = try #require(ProcessList().read()?.first { $0.id == me })
        #expect(facts.parent == getppid() && facts.session == max(getsid(me), 1) && facts.time > 0)
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        let seconds = Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6
        #expect(abs(facts.time - seconds) < 0.5, "the unit of the kernel's times")
        #expect(ProcessList.folder(of: me) == FileManager.default.currentDirectoryPath && ProcessList.path(of: me)?.hasPrefix("/") == true)
        #expect(ProcessList.folder(of: -1) == nil && ProcessList.path(of: -1) == nil)
    }

    @Test func seesAChildThatIsOverUntilItsParentTakesNotice() throws {
        var child: pid_t = 0
        var arguments: [UnsafeMutablePointer<CChar>?] = [strdup("/usr/bin/true"), nil]
        defer { free(arguments[0]) }
        try #require(posix_spawn(&child, "/usr/bin/true", nil, nil, &arguments, nil) == 0)
        let list = ProcessList()
        var state = siginfo_t()
        waitid(P_PID, id_t(child), &state, WEXITED | WNOWAIT) // it is over, and may still be asked about
        #expect(list.read()?.first { $0.id == child }?.parent == getpid())
        waitpid(child, nil, 0)
        #expect(list.read()?.contains { $0.id == child } == false)
    }
}

struct MacStrainSourceTests {
    /// A system whose signs and notices are the test's.
    private final class System: @unchecked Sendable { // behind the lock
        private let lock = NSLock()
        private var signs = StrainSigns(), notice: (@Sendable () -> Void)?
        let looks = Counter(), releases = Counter()

        func set(_ signs: StrainSigns) { lock.withLock { self.signs = signs } }
        func tell() { lock.withLock { notice }?() }
        var isWatched: Bool { lock.withLock { notice != nil } }
        var system: MacStrainSource.System {
            .init(
                signs: { self.looks.add(); return self.lock.withLock { self.signs } },
                notices: { notice in self.lock.withLock { self.notice = notice }; return Held { self.releases.add() } }
            )
        }
    }

    @Test func aCalmMacIsLookedAtSeldomUnlessThereIsANotice() async throws {
        let mac = System(), source = MacStrainSource(system: mac.system, pause: .milliseconds(10))
        var told = source.signs().makeAsyncIterator()
        #expect(await told.next() == StrainSigns())
        try await Task.sleep(for: .milliseconds(80))
        #expect(mac.looks.value == 1, "a calm Mac is left alone")
        mac.set(StrainSigns(heat: .serious))
        mac.tell()
        #expect(await told.next() == StrainSigns(heat: .serious))
    }

    @Test func aLoadThatGrowsUnnoticedIsFound() async {
        let mac = System(), source = MacStrainSource(system: mac.system, pause: .seconds(60), calmPause: .milliseconds(10))
        var told = source.signs().makeAsyncIterator()
        #expect(await told.next() == StrainSigns())
        mac.set(StrainSigns(load: 3)) // no notice tells of it
        #expect(await told.next()?.load == 3)
    }

    @Test func looksAgainWhileSomethingSuggestsWork() async throws {
        let mac = System(), source = MacStrainSource(system: mac.system, pause: .milliseconds(10))
        mac.set(StrainSigns(load: 1))
        var told = source.signs().makeAsyncIterator()
        #expect(await told.next()?.load == 1)
        #expect(await eventually { mac.looks.value > 3 })
        mac.set(StrainSigns(load: 3)) // no notice tells of it
        #expect(await told.next()?.load == 3, "and what was the same was not told again")
        mac.set(StrainSigns(load: 0.1))
        #expect(await told.next()?.load == 0.1)
        try await Task.sleep(for: .milliseconds(30))
        let looks = mac.looks.value
        try await Task.sleep(for: .milliseconds(80))
        #expect(mac.looks.value == looks)
    }

    @Test func aNoticeDoesNotAddASecondRound() async throws {
        let mac = System(), source = MacStrainSource(system: mac.system, pause: .milliseconds(200))
        mac.set(StrainSigns(load: 1))
        let listening = Task { for await _ in source.signs() {} }
        #expect(await eventually { mac.looks.value == 1 })
        for count in 2...6 {
            try await Task.sleep(for: .milliseconds(20))
            mac.tell()
            #expect(await eventually { mac.looks.value == count })
        }
        try await Task.sleep(for: .milliseconds(320))
        #expect(mac.looks.value <= 8, "one round goes on, not six: \(mac.looks.value)")
        listening.cancel()
    }

    @Test func letsGoOfTheNoticesWhenNobodyListens() async {
        let mac = System(), source = MacStrainSource(system: mac.system, pause: .milliseconds(5))
        mac.set(StrainSigns(load: 1))
        let listening = Task { for await _ in source.signs() {} }
        #expect(await eventually { mac.looks.value > 2 })
        listening.cancel()
        #expect(await eventually { mac.releases.value == 1 })
        let looks = mac.looks.value
        try? await Task.sleep(for: .milliseconds(40))
        #expect(mac.looks.value <= looks + 1)
    }

    @Test func theSystemsWordsAreUnderstood() {
        #expect([ProcessInfo.ThermalState.nominal, .fair, .serious, .critical].map(StrainSigns.Heat.init) == [.nominal, .fair, .serious, .serious])
        #expect([nil, 1, 2, 4].map(MemoryPressure.init(level:)) == [.normal, .normal, .short, .critical])
        let signs = MacStrainSource.System.ofThisMac.signs()
        #expect(signs.load > 0 && signs.load < 100)
        withExtendedLifetime(MacStrainSource.System.ofThisMac.notices {}) {}
    }
}
