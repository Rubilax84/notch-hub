import AppKit
import HubStyle
@testable import HubKit
@testable import LoadCore
@testable import LoadFeature
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

@MainActor @Suite(.timeLimit(.minutes(1)))
struct StrainStoreTests {
    private let bench = Bench()

    /// The module runs and its source is listened to.
    private func start() async -> Task<Void, Never> {
        let run = Task { [module = bench.module] in await module.run() }
        #expect(await eventually { bench.strain.told.listening == 1 })
        return run
    }

    @Test func theGaugeComesAfterTwentySecondsAndTheHubIsTold() async {
        let run = await start()
        bench.strain.told.say(StrainSigns(load: 4))
        #expect(await eventually { bench.waits == [.seconds(20)] })
        #expect(bench.strainStore.shown == nil && bench.told == 0 && bench.module.glance() == nil)
        bench.pass(20)
        bench.wake()
        #expect(await eventually { bench.strainStore.shown == .work })
        #expect(bench.told == 1 && bench.module.glance()?.urgency == .warning && bench.module.happenings().count == 1)

        bench.pass(5)
        bench.strain.told.say(StrainSigns())
        #expect(await eventually { bench.waits.count == 2 })
        #expect(bench.module.glance() != nil)
        bench.pass(20)
        bench.wake()
        #expect(await eventually { bench.strainStore.shown == nil })
        #expect(bench.told == 2 && bench.module.glance() == nil && bench.module.happenings().isEmpty)
        run.cancel()
    }

    @Test func aWaitThatNewsHasOvertakenDoesNothing() async {
        let run = await start()
        bench.strain.told.say(StrainSigns(load: 4))
        #expect(await eventually { bench.waits.count == 1 })
        bench.pass(10)
        bench.strain.told.say(StrainSigns())
        bench.pass(1)
        bench.strain.told.say(StrainSigns(memory: .short))
        #expect(await eventually { bench.waits.last == .seconds(20) && bench.waits.count == 2 })
        bench.pass(9)
        bench.wake()
        try? await Task.sleep(for: .milliseconds(20))
        #expect(bench.strainStore.shown == nil && bench.told == 0)
        run.cancel()
    }

    @Test func aReasonInPlaceOfAnotherIsTold() async {
        let run = await start()
        bench.strain.told.say(StrainSigns(load: 4))
        #expect(await eventually { bench.waits.count == 1 })
        bench.pass(20)
        bench.strain.told.say(StrainSigns(heat: .serious))
        #expect(await eventually { bench.strainStore.shown == .heat })
        bench.strain.told.say(StrainSigns(heat: .serious, load: 1))
        try? await Task.sleep(for: .milliseconds(20))
        #expect(bench.told == 1)
        run.cancel()
    }

    @Test func endsWithItsSource() async {
        let run = await start()
        // One that ends before it is listened to would be waited for without end.
        #expect(await eventually { bench.use.told.listening == 1 && bench.load.told.listening == 1 && bench.power.listening == 1 })
        bench.strain.told.finish()
        bench.use.told.finish()
        bench.load.told.finish()
        bench.power.finish()
        bench.work.finish()
        await run.value
    }
}

@MainActor @Suite(.timeLimit(.minutes(1)))
struct LoadStoreTests {
    private let bench = Bench()

    @Test func measuresOnlyWhileSomebodyLooks() async {
        let store = bench.loadStore
        #expect(store.sample == nil && bench.load.told.starts == 0)
        let look = Task { await store.look() }
        #expect(await eventually { bench.load.told.listening == 1 })
        bench.load.told.say(.working)
        #expect(await eventually { store.sample == .working })
        #expect(store.lastMinute.lines == [[.init(place: 1, use: 0.38)]])
        look.cancel()
        await look.value
        #expect(await eventually { bench.load.told.listening == 0 })
        #expect(store.sample == .working, "it stands until there is a new one")
        let again = Task { await store.look() }
        #expect(await eventually { bench.load.told.listening == 1 })
        var first = LoadSample.expected
        first.memory = .known(Memory(used: 1, total: 2))
        bench.load.told.say(first)
        #expect(await eventually { store.sample?.memory == first.memory })
        #expect(store.sample?.macPower == LoadSample.working.macPower && store.sample?.jobs == LoadSample.working.jobs, "no dash in between")
        again.cancel()
        await again.value
        #expect(store.lastMinute.lines.count == 1, "the last minute is still the last minute")
    }

    @Test func onceAtTheStartItMeasuresSoThatTheFirstLookFindsFigures() async {
        let store = bench.loadStore, follow = Task { await store.follow() }
        #expect(await eventually { bench.load.told.listening == 1 && bench.use.told.listening == 1 })
        bench.load.told.say(.expected)
        #expect(await eventually { store.sample == .expected })
        bench.load.told.say(.working)
        #expect(await eventually { store.sample == .working && bench.load.told.listening == 0 }, "two samples are enough")
        #expect(store.lastMinute.lines.isEmpty)
        bench.use.told.say(0.9)
        #expect(await eventually { store.sample?.processor == .known(0.9) }, "this one figure is always fresh")
        #expect(store.sample?.memory == LoadSample.working.memory && bench.load.told.starts == 1)
        follow.cancel()
        await follow.value
    }

    @Test func whoLooksAtTheStartHasOneMeasurementAndNotTwo() async {
        let store = bench.loadStore, follow = Task { await store.follow() }
        #expect(await eventually { bench.load.told.listening == 1 })
        let look = Task { await store.look() }
        #expect(await eventually { bench.load.told.listening == 2 })
        bench.load.told.say(.working)
        #expect(await eventually { bench.load.told.listening == 1 && store.lastMinute.lines.first?.count == 1 })
        look.cancel()
        follow.cancel()
        await look.value
        await follow.value
        #expect(await eventually { bench.load.told.listening == 0 })
    }

    @Test func theLastMinuteIsKnownBeforeAnybodyLooks() async {
        let store = bench.loadStore, follow = Task { await store.follow() }
        #expect(await eventually { bench.use.told.listening == 1 })
        for (index, use) in [0.1, 0.2].enumerated() {
            bench.use.told.say(use)
            #expect(await eventually { store.lastMinute.lines.first?.count == index + 1 })
            bench.pass(2)
        }
        #expect(store.sample == nil && bench.load.told.starts == 1, "nothing else is measured for it")

        let look = Task { await store.look() }
        #expect(await eventually { bench.load.told.listening == 2 })
        bench.load.told.say(.working)
        #expect(await eventually { store.lastMinute.lines.map { $0.map(\.use) } == [[0.1, 0.2, 0.38]] }, "one line without a gap")
        bench.pass(1)
        bench.use.told.say(0.9)
        try? await Task.sleep(for: .milliseconds(30))
        #expect(store.lastMinute.lines.first?.count == 3, "one point for one moment")
        bench.pass(2)
        bench.use.told.say(0.8)
        #expect(await eventually { store.lastMinute.lines.first?.last?.use == 0.8 }, "the measurement is late")
        look.cancel()
        await look.value
        bench.use.told.say(0.3)
        #expect(await eventually { store.lastMinute.lines.first?.last?.use == 0.3 })
        follow.cancel()
        await follow.value
        #expect(await eventually { bench.use.told.listening == 0 })
    }

    @Test func viewersOnSeveralDisplaysShareOneMeasurement() async {
        let store = bench.loadStore
        let first = Task { await store.look() }
        #expect(await eventually { bench.load.told.listening == 1 })
        let second = Task { await store.look() }
        try? await Task.sleep(for: .milliseconds(20))
        #expect(bench.load.told.starts == 1)
        first.cancel()
        await first.value
        bench.load.told.say(.working)
        #expect(await eventually { store.sample == .working }, "the other one still looks")
        second.cancel()
        await second.value
        #expect(await eventually { bench.load.told.listening == 0 })
        let again = Task { await store.look() }
        #expect(await eventually { bench.load.told.listening == 1 && bench.load.told.starts == 2 })
        again.cancel()
        await again.value
    }

    @Test func aSampleWithoutTheProcessorLeavesAGap() async {
        let look = Task { [store = bench.loadStore] in await store.look() }
        #expect(await eventually { bench.load.told.listening == 1 })
        bench.load.told.say(.expected)
        #expect(await eventually { bench.loadStore.sample == .expected })
        #expect(bench.loadStore.lastMinute.lines.isEmpty)
        look.cancel()
        await look.value
        #expect(bench.loadStore.sample != nil)
    }
}

@MainActor @Suite(.timeLimit(.minutes(1)))
struct LoadModuleTests {
    @Test func keepsTheContractInEachState() async {
        let bench = Bench()
        #expect(ModuleContract.breaches(of: bench.module).isEmpty)
        let run = Task { [module = bench.module] in await module.run() }
        #expect(await eventually { bench.strain.told.listening == 1 })
        for (signs, strain) in [(StrainSigns(load: 4), Strain.work), (StrainSigns(memory: .short), .memory), (StrainSigns(heat: .serious), .heat)] {
            bench.strain.told.say(signs)
            if bench.strainStore.shown == nil {
                #expect(await eventually { !bench.waits.isEmpty })
                bench.pass(20)
                bench.wake()
            }
            #expect(await eventually { bench.strainStore.shown == strain })
            #expect(ModuleContract.breaches(of: bench.module).isEmpty)
        }
        run.cancel()
        #expect(await ModuleContract.endsWhenCancelled(bench.module))
        #expect(await eventually { bench.strain.told.listening == 0 })
    }

    @Test func endsWhenCancelledWhileItWaits() async {
        let bench = Bench()
        #expect(await ModuleContract.endsWhenCancelled(.load(from: FakeLoad(), uses: FakeUse(), strains: FakeStrain(), awake: bench.awake, glows: { true })))
        let run = Task { [module = bench.module] in await module.run() }
        #expect(await eventually { bench.strain.told.listening == 1 })
        bench.strain.told.say(StrainSigns(load: 4))
        #expect(await eventually { bench.waits.count == 1 })
        run.cancel()
        await run.value
        bench.pass(20)
        bench.wake()
        try? await Task.sleep(for: .milliseconds(20))
        #expect(bench.strainStore.shown == nil)
    }

    @Test func nothingPrivateAndNoNumberIsBesideTheCamera() {
        for strain in Strain.allCases {
            let glance = Glance(strain)
            #expect(glance.text == nil && glance.label == strain.title && glance.urgency == .warning)
            #expect(NSImage(systemSymbolName: glance.symbol, accessibilityDescription: nil) != nil, "\(strain)")
        }
        #expect(Set(Strain.allCases.map(\.symbol)).count == 3 && Set(Strain.allCases.map(\.title)).count == 4)
        #expect(Strain.allCases.map { "\($0.words.what), \($0.words.state)" }.sorted() == ["Mac memory, Full", "Mac memory, Low", "Mac, Overloaded", "Mac, Too hot"])
        let happenings = Strain.allCases.map { Happening($0) }
        #expect(Set(happenings.map(\.what)).count == 4 && happenings.filter { $0.color == Palette.red }.map(\.weight) == [.failure, .failure])
        #expect(happenings.filter { $0.color == Palette.yellow }.map(\.weight) == [.warning, .warning])
    }
}

@MainActor
struct LoadWordsTests {
    private let locale = Locale(identifier: "en_GB")

    private func dials(_ sample: LoadSample, _ locale: Locale? = nil) -> [String] { sample.dials(locale: locale ?? self.locale).map { "\($0.line.title) \($0.line.text)" } }

    @Test func thePageHasFourDials() {
        #expect(dials(.working) == ["Processor 38%", "Heat 74°", "Memory 21 GB", "Power 16 W"])
        #expect(dials(.expected) == ["Processor –", "Heat –", "Memory –", "Power –"])
        #expect(dials(.publicOnly) == ["Processor 38%", "Memory 21 GB"])
        #expect(dials(LoadSample()).isEmpty)
        #expect(Set(LoadSample.working.dials().map(\.kind.symbol)).count == 4)
        for dial in LoadSample.working.dials() { #expect(NSImage(systemSymbolName: dial.kind.symbol, accessibilityDescription: nil) != nil) }
    }

    @Test func aDialIsAsFullAsItsFigure() {
        func shares(_ sample: LoadSample) -> [Double?] { sample.dials().map { $0.share.map { ($0 * 100).rounded() / 100 } } }
        #expect(shares(.working) == [0.38, 0.74, 0.67, 0.47], "ten cores draw about 25 W, the rest 10")
        #expect(shares(.expected) == [nil, nil, nil, nil])
        var sample = LoadSample()
        (sample.power, sample.memory) = (.known(ChipPower(processor: 25)), .known(Memory(used: 1, total: 0)))
        #expect(shares(sample) == [nil, 1], "as many cores as usual where they are not told, and no share of nothing")
        sample.cores = [CoreKind(name: "Super", count: 20)]
        #expect(shares(sample) == [nil, 0.5])
    }

    @Test func aSensorThatIsNotTheProcessorsIsCalledWhatItIs() {
        var sample = LoadSample()
        sample.temperature = .known(Temperature(celsius: 82, place: .hottestSensor))
        #expect(dials(sample) == ["Hottest sensor 82°"])
        #expect(dials(sample, Locale(identifier: "en_US")) == ["Hottest sensor 180°"])
    }

    @Test func powerWithoutAProcessorIsNotTheChips() {
        var sample = LoadSample()
        sample.power = .known(ChipPower(graphics: 3))
        #expect(dials(sample).isEmpty)
        sample.power = .known(ChipPower(processor: 9.96))
        #expect(dials(sample) == ["Chip power 10 W"])
        sample.macPower = .known(20)
        #expect(dials(sample) == ["Power 20 W"])
        (sample.power, sample.macPower) = (.missing, .pending)
        #expect(dials(sample) == ["Power –"], "it is on its way")
    }

    @Test func theTileIsSaidInWords() {
        let holder = MemoryHolder(name: "node", project: "shop", bytes: 7 << 30 + 100 << 20)
        #expect(LoadSample.working.spoken(strain: nil, locale: locale)
            == "Mac, Processor 38%, Heat 74°, Memory 21 GB, Power 16 W, swift-test, notch-hub, 2.4 cores")
        for strain in [nil, Strain.heat, .work] { #expect(LoadSample.working.culprit(of: strain, locale: locale) == Culprit(name: "swift-test", project: "notch-hub", figure: "2.4 cores")) }
        #expect(LoadSample.working.culprit(of: .memory, locale: locale) == Culprit(name: "node", project: "shop", figure: holder.text(locale: locale)))
        #expect(LoadSample.working.culprit(of: .memoryOut, locale: locale)?.name == "node" && Strain.memoryOut.spoken(holder: holder, locale: locale).hasPrefix("The Mac is out of memory, Most is used by node"))
        #expect(LoadSample.publicOnly.culprit(of: .memory, locale: locale) == nil && LoadSample().culprit(of: nil, locale: locale) == nil, "nobody is blamed for the wrong thing")
        #expect(LoadSample.working.spoken(strain: .memory, locale: locale).hasSuffix("node, shop, \(holder.text(locale: locale))"))
        #expect(LoadSample.expected.spoken(strain: .heat, locale: locale) == Strain.heat.title)
        #expect(Strain.memory.spoken(holder: holder, locale: locale) == "The Mac is low on memory, Most is used by node, shop, \(holder.text(locale: locale))")
        #expect(MemoryHolder(name: "a", bytes: 12 << 30).text(locale: locale) == "12 GB" && holder.text(locale: locale) == "7.1 GB")
        #expect(Strain.memory.spoken(holder: nil, locale: locale) == "The Mac is low on memory, Close something you do not need")
        for strain in [Strain.heat, .work] { #expect(strain.spoken(holder: holder, locale: locale) == "\(strain.title), \(strain.meaning)", "memory is not to blame") }
        #expect(LoadSample().spoken(strain: nil, locale: locale) == "Mac, It tells no figures")
        #expect(LoadSample().spoken(strain: nil, isAwake: true, locale: locale) == "Mac, It tells no figures, Kept awake")
    }

    @Test func onlyAMacThatTellsNothingAtAllIsSaidToBeSilent() {
        #expect(LoadSample().silence != nil)
        var graphics = LoadSample(), fan = LoadSample(), jobs = LoadSample()
        (graphics.graphics, fan.fans, jobs.jobs) = (.known(0.1), .pending, .known([]))
        for sample in [.expected, .publicOnly, graphics, fan, jobs] { #expect(sample.silence == nil) }
    }

    @Test func thePeakOfTheLastMinute() {
        var minute = LastMinute()
        #expect(minute.peak(locale: locale) == nil)
        let start = ContinuousClock.now
        for (second, use) in [(0.0, 0.2), (1, 0.71), (9, 0.4)] { minute.add(use, at: start + .seconds(second)) }
        #expect(minute.peak(locale: locale) == "71%", "on either side of a gap")
        #expect(minute.wave.map(\.count) == [2, 1] && minute.wave[1] == [Wave.Point(place: 1, value: 0.4)])
    }

    @Test func thePointTheLineComesFromIsNoPeakOfThisMinute() {
        var minute = LastMinute()
        let start = ContinuousClock.now
        for second in Array(stride(from: 0.0, through: 60, by: 2)) + [61] { minute.add(second == 0 ? 0.9 : 0.1, at: start + .seconds(second)) }
        #expect((minute.wave.first?.first?.place ?? 0) < 0 && minute.peak(locale: locale) == "10%")
    }

    private func inner(_ sample: LoadSample) -> [String] {
        sample.innerDials(locale: locale).map { [$0.line.title, $0.line.text, $0.detail].compactMap { $0 }.joined(separator: " ") }
    }

    @Test func theDialsBehindTheFirst() {
        #expect(inner(.working) == ["Super cores 62% 4.6 GHz", "Efficiency cores 21% 1.8 GHz", "Graphics 18% 0.3 W", "Fan 2,501 rpm"])
        #expect(LoadSample.working.innerDials().map(\.share) == [0.62, 0.21, 0.18, 2501.0 / 6550])
        #expect(LoadSample.working.innerDials().map(\.kind) == [.cores(0), .cores(1), .graphics, .fan])
        #expect(inner(.publicOnly) == ["Super cores 62%", "Efficiency cores 21%"])
        var awaited = LoadSample()
        (awaited.graphics, awaited.fans) = (.pending, .pending)
        awaited.cores = [CoreKind(name: "Super", count: 4), CoreKind(name: "Efficiency", count: 6)]
        #expect(inner(awaited) == ["Super cores –", "Efficiency cores –", "Graphics –", "Fan –"])
        #expect(awaited.innerDials().allSatisfy { $0.share == nil && $0.spoken.isEmpty })
        #expect(LoadSample.working.innerDials(locale: locale).map(\.spoken).first == "62%, 4.6 GHz")
        #expect(LoadSample().innerDials().isEmpty)
    }

    @Test func fansThatStandStillAreOff() {
        var sample = LoadSample()
        sample.fans = .known([Fan(turns: 0, most: 6000)])
        #expect(inner(sample) == ["Fan Off"] && sample.innerDials()[0].share == 0)
        sample.fans = .known([Fan(turns: 0, most: 6000), Fan(turns: 1200, most: 6000)])
        #expect(inner(sample) == ["Fans 1,200 rpm"] && sample.innerDials()[0].share == 0.2)
        sample.fans = .known([Fan(turns: 1200)])
        #expect(inner(sample) == ["Fan 1,200 rpm"] && sample.innerDials()[0].share == nil, "how much it can is not told")
    }

    @Test func aJobIsSaidInWords() {
        let job = Job(id: .init(process: 1, start: 1), name: "swift-test", project: "shop", share: 2.404)
        #expect(job.coresText(locale: locale) == "2.4 cores" && job.coresText(locale: locale, withUnit: false) == "2.4")
        #expect(job.coresText(locale: Locale(identifier: "uk_UA"), withUnit: false) == "2,4")
        #expect(job.spoken(locale: locale) == "swift-test, shop, 2.4 cores")
        #expect(Job(id: job.id, name: "make", share: 0.1).spoken(locale: locale) == "make, 0.1 cores")
    }

    @Test func eachKindOfJobHasItsSymbol() {
        let jobs = [Job(id: .init(process: 1, start: 1), name: "a", project: "p", share: 1), Job(id: .init(process: 2, start: 1), name: "b", share: 1),
                    Job(id: .init(process: 0, start: 0), name: "c", share: 1)]
        #expect(jobs.map(\.kind) == [.command, .app, .rest] && Set(jobs.map(\.kind.symbol)).count == 3)
        for job in jobs { #expect(NSImage(systemSymbolName: job.kind.symbol, accessibilityDescription: nil) != nil) }
    }
}

@MainActor
struct LoadLookTests {
    @Test func theTileTurnsYellowAndRedWithTheReason() {
        #expect(Strain.allCases.map(\.tint) == [.failure, .failure, .warning, .warning])
        #expect(Glance(.heat).color == Palette.rose && Glance(.memory).color == Palette.yellow)
        #expect(Set(Strain.allCases.map(\.name)).count == 4 && Strain.allCases.allSatisfy { $0.name.contains("Mac") }, "the tile still names itself")
    }

    @Test func wordsCanBeReadOnItsTiles() {
        let bench = Bench(), tile = ModuleTile.load(bench.loadStore, bench.strainStore, bench.awake).tint
        #expect(tile == Tint(Palette.cyan, Palette.blue))
        for color in [Palette.cyan, .white] { #expect(Contrast.least(color, on: tile) >= Contrast.enough) }
        #expect(Contrast.leastQuiet(on: tile) >= Contrast.enough)
        for kind in [Job.Kind.command, .app, .rest] { #expect(Contrast.least(kind.colors[0], on: JobList.tint) >= Contrast.enough, "\(kind)") }
        #expect(Contrast.leastQuiet(on: JobList.tint) >= Contrast.enough)
    }
}

/// The section in the real shell, outside of every display.
@MainActor @Suite(.serialized)
struct LoadViewTests {
    private let screen = Screen(id: 9, frame: CGRect(x: -20000, y: -20000, width: 1512, height: 982), camera: .notch(CGRect(x: -19336.5, y: -19050, width: 185, height: 32)))

    @Test func measuresWhileTheTileOrThePageIsSeen() async throws {
        let bench = Bench()
        let shell = bench.shell(Surroundings(screens: { [screen] }, pointer: { .zero }, announce: { _ in }))
        shell.arrange()
        defer { shell.surfaces.values.forEach { $0.remove() } }
        let surface = try #require(shell.surfaces[9]), panel = try #require(surface.panel)
        #expect(await eventually { bench.strain.told.listening == 1 && bench.load.told.listening == 1 })
        bench.load.told.say(.expected)
        bench.load.told.say(.expected)
        #expect(await eventually { bench.load.told.listening == 0 }, "once at the start")

        surface.handle(.clicked)
        #expect(await eventually { bench.load.told.listening == 1 })
        bench.load.told.say(.working)
        func tile() -> NSObject? { AccessibleTree(panel).elements.first { ($0.value(forKey: "accessibilityLabel") as? String)?.hasPrefix("Mac, Processor 38%") == true } }
        #expect(await eventually { tile() != nil }, "the words of the tile follow the figures")
        #expect(!AccessibleTree(panel).words.contains("swift-test"), "nothing is read twice")

        tile()?.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
        #expect(await eventually { AccessibleTree(panel).words.contains { $0.hasPrefix("Efficiency cores") } })
        #expect(AccessibleTree(panel).words.contains { $0.hasPrefix("swift-test, notch-hub, 2") })
        try await Task.sleep(for: .milliseconds(600)) // the overview is gone
        #expect(bench.load.told.starts == 2 && bench.load.told.listening == 1, "one measurement goes on from the tile to the page")

        shell.displaysChanged(areAwake: false)
        #expect(await eventually { bench.load.told.listening == 0 }, "nobody looks at a display that sleeps")
        shell.displaysChanged(areAwake: true)
        #expect(await eventually { bench.load.told.listening == 1 && AccessibleTree(panel).button("Back") != nil }, "and the page is there again")

        surface.handle(.dismissed)
        #expect(await eventually { bench.load.told.listening == 0 })
        #expect(bench.strain.told.listening == 1, "the closed notch goes on watching")
    }

    @Test func aPageWithoutAnyFigureSaysSo() async throws {
        let bench = Bench()
        let shell = bench.shell(Surroundings(screens: { [screen] }, pointer: { .zero }, announce: { _ in }))
        shell.arrange()
        defer { shell.surfaces.values.forEach { $0.remove() } }
        let surface = try #require(shell.surfaces[9]), panel = try #require(surface.panel)
        surface.handle(.clicked)
        #expect(await eventually { bench.load.told.listening == 2 })
        bench.load.told.say(LoadSample())
        #expect(await eventually { bench.loadStore.sample == LoadSample() })
        func tile() -> NSObject? { AccessibleTree(panel).elements.first { ($0.value(forKey: "accessibilityLabel") as? String)?.hasPrefix("Mac") == true && $0.value(forKey: "accessibilityRole") as? String == "AXButton" } }
        #expect(await eventually { tile() != nil })
        tile()?.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
        #expect(await eventually { AccessibleTree(panel).button("Back") != nil })
        #expect(await eventually { AccessibleTree(panel).words.contains("It tells no figures") })
        bench.load.told.say(.working)
        #expect(await eventually { !AccessibleTree(panel).words.contains("It tells no figures") })
    }

    @Test func saysWhyItChokes() async throws {
        let bench = Bench()
        let shell = bench.shell(Surroundings(screens: { [screen] }, pointer: { .zero }, announce: { _ in }))
        shell.arrange()
        defer { shell.surfaces.values.forEach { $0.remove() } }
        let surface = try #require(shell.surfaces[9]), panel = try #require(surface.panel)
        #expect(await eventually { bench.strain.told.listening == 1 })
        surface.handle(.clicked)
        #expect(await eventually { bench.load.told.listening == 2 })
        #expect(await eventually { AccessibleTree(panel).button("Mac") != nil })
        bench.strain.told.say(StrainSigns(memory: .short))
        #expect(await eventually { bench.waits.count == 1 })
        bench.pass(20)
        bench.wake()
        #expect(await eventually { AccessibleTree(panel).button(Strain.memory.title) != nil })
        AccessibleTree(panel).button(Strain.memory.title)?.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
        #expect(await eventually { AccessibleTree(panel).button("Back") != nil && AccessibleTree(panel).words.contains(Strain.memory.spoken(holder: nil)) })

        var sample = LoadSample.publicOnly
        sample.memoryHolder = LoadSample.working.memoryHolder
        bench.load.told.say(sample)
        #expect(await eventually { AccessibleTree(panel).words.contains(Strain.memory.spoken(holder: LoadSample.working.memoryHolder.value)) }, "who has it is told as soon as it is known")
    }

    /// Of the page itself, as tall as it is at rest: on its way there the hub may have any height.
    @Test func theHubDoesNotJumpWhenAJobEnds() async throws {
        let bench = Bench()
        let looking = Task { await bench.loadStore.look() }
        defer { looking.cancel() }
        #expect(await eventually { bench.load.told.listening == 1 })
        func height(_ jobs: Figure<[Job]>) async -> CGFloat {
            var sample = LoadSample.publicOnly
            sample.jobs = jobs
            bench.load.told.say(sample)
            #expect(await eventually { bench.loadStore.sample == sample })
            // A new one each time: one that stands already goes to its new height by and by.
            let page = LoadPage(store: bench.loadStore, strain: bench.strainStore, awake: bench.awake).frame(width: SurfaceLayout.openWidth)
            return NSHostingView(rootView: page).fittingSize.height
        }
        let full = await height(LoadSample.publicOnly.jobs)
        #expect(await height(.known([])) == full)
        #expect(await height(.missing) < full - 60, "jobs that nobody tells have no room")
    }
}
