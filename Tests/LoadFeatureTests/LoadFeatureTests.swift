import AppKit
@testable import HubKit
@testable import LoadCore
@testable import LoadFeature
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

@MainActor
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
        #expect(bench.told == 1 && bench.module.glance()?.urgency == .warning)

        bench.pass(5)
        bench.strain.told.say(StrainSigns())
        #expect(await eventually { bench.waits.count == 2 })
        #expect(bench.module.glance() != nil)
        bench.pass(20)
        bench.wake()
        #expect(await eventually { bench.strainStore.shown == nil })
        #expect(bench.told == 2 && bench.module.glance() == nil)
        run.cancel()
    }

    @Test func aWaitThatNewsHasOvertakenDoesNothing() async {
        let run = await start()
        bench.strain.told.say(StrainSigns(load: 4))
        #expect(await eventually { bench.waits.count == 1 })
        bench.pass(10)
        bench.strain.told.say(StrainSigns())
        bench.pass(1)
        bench.strain.told.say(StrainSigns(isMemoryShort: true))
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
        bench.strain.told.finish()
        await run.value
    }
}

@MainActor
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
        #expect(store.sample == LoadSample.working.awaited, "old figures do not pass for new ones")
        #expect(store.lastMinute.lines.count == 1, "the last minute is still the last minute")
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

@MainActor
struct LoadModuleTests {
    @Test func keepsTheContractInEachState() async {
        let bench = Bench()
        #expect(ModuleContract.breaches(of: bench.module).isEmpty)
        let run = Task { [module = bench.module] in await module.run() }
        #expect(await eventually { bench.strain.told.listening == 1 })
        for (signs, strain) in [(StrainSigns(load: 4), Strain.work), (StrainSigns(isMemoryShort: true), .memory), (StrainSigns(heat: .serious), .heat)] {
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
        #expect(await ModuleContract.endsWhenCancelled(.load(from: FakeLoad(), strains: FakeStrain())))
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
        #expect(Set(Strain.allCases.map(\.symbol)).count == 3 && Set(Strain.allCases.map(\.title)).count == 3)
    }
}

@MainActor
struct LoadWordsTests {
    private let locale = Locale(identifier: "en_GB")
    private func texts(_ lines: [Line]) -> [String] { lines.map { "\($0.title) \($0.text)" } }

    @Test func theRowHasFourFigures() {
        #expect(texts(LoadSample.working.headlines(locale: locale)) == ["Power 8.6 W", "Processor 38%", "Temperature 74°C", "Memory 21 GB"])
        #expect(texts(LoadSample.expected.headlines(locale: locale)) == ["Power –", "Processor –", "Temperature –", "Memory –"])
        #expect(texts(LoadSample.publicOnly.headlines(locale: locale)) == ["Processor 38%", "Memory 21 GB"])
        #expect(LoadSample().headlines(locale: locale).isEmpty)
    }

    @Test func aSensorThatIsNotTheProcessorsIsCalledWhatItIs() {
        var sample = LoadSample()
        sample.temperature = .known(Temperature(celsius: 82, place: .hottestSensor))
        #expect(texts(sample.headlines(locale: locale)) == ["Hottest sensor 82°C"])
        #expect(texts(sample.headlines(locale: Locale(identifier: "en_US"))) == ["Hottest sensor 180°F"])
    }

    @Test func powerWithoutAProcessorIsNotTheChips() {
        var sample = LoadSample()
        sample.power = .known(ChipPower(graphics: 3))
        #expect(sample.headlines(locale: locale).isEmpty)
        #expect(texts(sample.details(locale: locale)) == ["Graphics 3.0 W"])
        sample.power = .known(ChipPower(processor: 9.96))
        #expect(texts(sample.headlines(locale: locale)) == ["Power 10 W"])
    }

    @Test func theDetails() {
        #expect(texts(LoadSample.working.details(locale: locale)) == [
            "Super cores 62%, 4.6 GHz", "Efficiency cores 21%, 1.8 GHz", "Processor 8.2 W", "Graphics 18%, 0.3 W", "Neural engine 0.0 W",
            "Memory 21.3 of 32 GB", "Whole Mac 16 W", "Fan 2,501 rpm",
        ])
        #expect(texts(LoadSample.publicOnly.details(locale: locale)) == ["Super cores 62%", "Efficiency cores 21%", "Memory 21.3 of 32 GB"])
        #expect(texts(LoadSample.working.awaited.details(locale: locale)) == [
            "Super cores –", "Efficiency cores –", "Processor –", "Graphics –", "Neural engine –", "Memory –", "Whole Mac –", "Fan –",
        ])
        #expect(LoadSample().details(locale: locale).isEmpty)
    }

    @Test func oneAwaitedFigureOfTwoIsNotShownAsADash() {
        var sample = LoadSample()
        (sample.graphics, sample.power) = (.known(0.5), .pending)
        #expect(texts(sample.details(locale: locale)) == ["Processor –", "Graphics 50%", "Neural engine –"])
    }

    @Test func fansThatStandStillAreOff() {
        var sample = LoadSample()
        sample.fans = .known([0])
        #expect(texts(sample.details(locale: locale)) == ["Fan Off"])
        sample.fans = .known([0, 1200])
        #expect(texts(sample.details(locale: locale)) == ["Fans 0 and 1,200 rpm"])
    }

    @Test func aJobIsSaidInWords() {
        let job = Job(id: .init(process: 1, start: 1), name: "swift-test", project: "shop", share: 2.404)
        #expect(job.shareText(locale: locale) == "240%" && job.spoken(locale: locale) == "swift-test, shop, 240% of a core")
        #expect(Job(id: job.id, name: "make", share: 0.1).spoken(locale: locale) == "make, 10% of a core")
    }

    @Test func theGraphStaysInItsFrame() {
        let line: [LastMinute.Point] = [.init(place: 0, use: 0), .init(place: 0.5, use: 1.4), .init(place: 1, use: 0.5)]
        let rect = CGRect(x: 10, y: 0, width: 100, height: 20)
        #expect(MinuteShape(lines: [line], isFilled: false).path(in: rect).boundingRect == CGRect(x: 10, y: 0, width: 100, height: 20))
        #expect(MinuteShape(lines: [line], isFilled: true).path(in: rect).contains(CGPoint(x: 60, y: 19)))
        #expect(MinuteShape(lines: [], isFilled: true).path(in: rect).isEmpty && MinuteShape(lines: [[]], isFilled: false).path(in: rect).isEmpty)
    }
}

/// The section in the real shell, outside of every display.
@MainActor @Suite(.serialized)
struct LoadViewTests {
    private let screen = Screen(id: 9, frame: CGRect(x: -20000, y: -20000, width: 1512, height: 982), camera: .notch(CGRect(x: -19336.5, y: -19050, width: 185, height: 32)))

    @Test func measuresWhileOpenAndUnfoldsOnAClick() async throws {
        let bench = Bench()
        let shell = bench.shell(Surroundings(screens: { [screen] }, pointer: { .zero }, announce: { _ in }))
        shell.arrange()
        defer { shell.surfaces.values.forEach { $0.remove() } }
        let surface = try #require(shell.surfaces[9]), panel = try #require(surface.panel)
        #expect(await eventually { bench.strain.told.listening == 1 })
        #expect(bench.load.told.starts == 0)

        surface.handle(.clicked)
        #expect(await eventually { bench.load.told.listening == 1 })
        bench.load.told.say(.working)
        #expect(await eventually { AccessibleTree(panel).words.contains { $0.hasPrefix("swift-test, notch-hub, 240") } })
        let button = try #require(AccessibleTree(panel).button("Mac load"))
        #expect((button.value(forKey: "accessibilityValue") as? String)?.contains("Processor 38") == true)
        #expect(!AccessibleTree(panel).words.contains { $0.hasPrefix("Whole Mac") })
        button.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
        #expect(await eventually { AccessibleTree(panel).words.contains { $0.hasPrefix("Whole Mac") } })
        AccessibleTree(panel).button("Mac load")?.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
        #expect(await eventually { !AccessibleTree(panel).words.contains { $0.hasPrefix("Whole Mac") } })

        surface.handle(.dismissed)
        #expect(await eventually { bench.load.told.listening == 0 })
        #expect(bench.strain.told.listening == 1, "the closed notch goes on watching")
    }

    @Test func saysWhyItChokesAndLeavesOutJobsNobodyTells() async throws {
        let bench = Bench()
        let shell = bench.shell(Surroundings(screens: { [screen] }, pointer: { .zero }, announce: { _ in }))
        shell.arrange()
        defer { shell.surfaces.values.forEach { $0.remove() } }
        let surface = try #require(shell.surfaces[9]), panel = try #require(surface.panel)
        #expect(await eventually { bench.strain.told.listening == 1 })
        surface.handle(.clicked)
        #expect(await eventually { bench.load.told.listening == 1 })
        #expect(!AccessibleTree(panel).words.contains(Strain.memory.title))
        bench.strain.told.say(StrainSigns(isMemoryShort: true))
        #expect(await eventually { bench.waits.count == 1 })
        bench.pass(20)
        bench.wake()
        #expect(await eventually { AccessibleTree(panel).words.contains(Strain.memory.title) })

        func height() -> CGFloat { surface.model.drawnSize.height }
        bench.load.told.say(.working)
        #expect(await eventually { bench.loadStore.sample == .working })
        try await Task.sleep(for: .milliseconds(600))
        let full = height()
        var sample = LoadSample.working
        sample.jobs = .known([])
        bench.load.told.say(sample)
        try await Task.sleep(for: .milliseconds(400))
        #expect(height() == full, "the hub does not jump when a job ends")
        sample.jobs = .missing
        bench.load.told.say(sample)
        #expect(await eventually { height() < full - 60 })
    }
}
