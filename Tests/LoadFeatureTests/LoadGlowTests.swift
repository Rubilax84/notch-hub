@testable import HubKit
import HubStyle
import LoadCore
@testable import LoadFeature
import SwiftUI
import Testing
import TestSupport

@MainActor
struct LoadGlowTests {
    private let bench = Bench()

    private func start() async -> Task<Void, Never> {
        let run = Task { [module = bench.module] in await module.run() }
        #expect(await eventually { bench.strain.told.listening == 1 && bench.use.told.listening == 1 })
        return run
    }

    /// So busy for some time while the hub is closed.
    private func work(_ use: Double, for figures: Int = 14) {
        for _ in 0..<figures { bench.workLevel.take(use); bench.pass(2) }
    }

    @Test func theClosedNotchGlowsYellowAndThenRed() {
        #expect(bench.module.glow() == nil)
        work(0.75)
        #expect(bench.module.glow() == Palette.yellow && bench.toldOfWork == 1)
        work(0.9)
        #expect(bench.module.glow() == Palette.yellow && bench.toldOfWork == 2)
        work(1)
        #expect(bench.module.glow() == Palette.red)
        work(0)
        #expect(bench.module.glow() == nil)
        #expect(bench.module.glance() == nil && bench.module.happenings().isEmpty, "it only glows: nothing has happened")
    }

    @Test func aStrainGlowsTooAndTheWorseOneCounts() async {
        let run = await start()
        for (signs, color) in [(StrainSigns(memory: .short), Palette.yellow), (StrainSigns(memory: .critical), Palette.red), (StrainSigns(load: 4), Palette.yellow), (StrainSigns(heat: .serious), Palette.red)] {
            bench.strain.told.say(signs)
            if bench.strainStore.shown == nil {
                #expect(await eventually { !bench.waits.isEmpty })
                bench.pass(20)
                bench.wake()
            }
            #expect(await eventually { bench.module.glow() == color })
        }
        bench.strain.told.say(StrainSigns(load: 4))
        #expect(await eventually { bench.strainStore.shown == .work })
        work(1, for: 30)
        #expect(bench.module.glow() == Palette.red)
        run.cancel()
    }

    @Test func whoDoesNotWantItHasNoneAtOnce() async {
        let run = await start()
        work(1)
        #expect(bench.module.glow() != nil)
        let before = bench.heard
        bench.glows.isOn = false
        #expect(await eventually { bench.heard > before } && bench.module.glow() == nil)
        bench.glows.isOn = true
        #expect(await eventually { bench.module.glow() != nil })
        run.cancel()
    }

    @Test func itIsFedWhileTheHubIsClosedAndWhileItIsOpen() async {
        let run = await start()
        bench.use.told.say(0.5)
        #expect(await eventually { bench.loadStore.lastMinute.lines.count == 1 })
        #expect(bench.usesSeen == [0.5])
        let look = Task { await bench.loadStore.look() }
        #expect(await eventually { bench.load.told.starts == 2 }, "beside the first measurement")
        bench.load.told.say(.choking)
        #expect(await eventually { bench.usesSeen == [0.5, 1] })
        look.cancel()
        run.cancel()
    }

    @Test func aRingGlowsAtOnceWhereItsFigureIsUnusual() {
        func levels(_ sample: LoadSample) -> [LoadLevel] { sample.dials().map(\.level) }
        #expect(levels(.working) == [.usual, .usual, .usual, .usual] && levels(.expected) == [.usual, .usual, .usual, .usual])
        var sample = LoadSample.choking
        #expect(levels(sample) == [.extreme, .high, .usual, .usual], "many watts are nothing bad")
        sample.memory = .known(Memory(used: 30 << 30, total: 32 << 30))
        #expect(levels(sample)[2] == .usual, "nor is a full memory")
        sample.memory = .known(Memory(used: 1 << 30, total: 32 << 30, pressure: .short))
        #expect(levels(sample)[2] == .raised)
        #expect(sample.dials().map { $0.colors[0] } == [Palette.red, Palette.orange, Palette.yellow, Palette.green])
        #expect(LoadSample.working.dials().allSatisfy { !LoadLevel.allCases.compactMap(\.ring).contains($0.colors) && $0.colors == $0.kind.colors }, "a cool ring does not look like a warning")
        #expect(sample.innerDials().allSatisfy { $0.level == .usual })
    }

    @Test func eachLevelHasItsColourAndItsWord() {
        #expect(LoadLevel.allCases.map(\.glow) == [nil, Palette.yellow, Palette.yellow, Palette.red], "orange waits for the user")
        #expect(LoadLevel.allCases.map { $0.ring?.first } == [nil, Palette.yellow, Palette.orange, Palette.red])
        #expect(LoadSample.choking.dials(locale: Locale(identifier: "en_GB")).prefix(2).map(\.spoken) == ["100%, very high", "102°, high"])
        #expect(LoadSample.working.dials(locale: Locale(identifier: "en_GB"))[0].spoken == "38%")
    }
}
