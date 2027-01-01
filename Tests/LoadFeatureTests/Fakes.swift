import Foundation
@testable import HubKit
import KeepAwake
import LoadCore
import Observation
@testable import LoadFeature
@testable import NotchShell
import SwiftUI
import TestSupport

/// Says what the test tells it to, to everybody who listens, and counts them.
final class Telling<Value: Sendable>: @unchecked Sendable { // behind the lock
    private let lock = NSLock()
    private var listeners: [UUID: AsyncStream<Value>.Continuation] = [:]
    private var asked = 0

    var listening: Int { lock.withLock { listeners.count } }
    /// How often somebody began to listen.
    var starts: Int { lock.withLock { asked } }

    func stream() -> AsyncStream<Value> {
        AsyncStream { continuation in
            let id = UUID()
            lock.withLock { (listeners[id], asked) = (continuation, asked + 1) }
            continuation.onTermination = { [weak self] _ in self?.lock.withLock { self?.listeners[id] = nil } }
        }
    }

    func say(_ value: Value) { lock.withLock { Array(listeners.values) }.forEach { $0.yield(value) } }
    func finish() { lock.withLock { Array(listeners.values) }.forEach { $0.finish() } }
}

struct FakeLoad: LoadSource {
    let told = Telling<LoadSample>()
    func samples() -> AsyncStream<LoadSample> { told.stream() }
}

struct FakeUse: UseSource {
    let told = Telling<Double>()
    func uses() -> AsyncStream<Double> { told.stream() }
}

struct FakeStrain: StrainSource {
    let told = Telling<StrainSigns>()
    func signs() -> AsyncStream<StrainSigns> { told.stream() }
}

/// The switch in the settings.
@MainActor @Observable
final class Wish { var isOn = true }

/// The module with sources and a clock of a test's own.
@MainActor
final class Bench {
    let load = FakeLoad(), use = FakeUse(), strain = FakeStrain()
    let changes = ModuleChanges()
    /// The same time by the clock that stands still in a sleep, and by the one that does not.
    private(set) var now = SuspendingClock.now, wallNow = ContinuousClock.now
    /// What the store asked to wait for; ends when the test says so.
    private(set) var waits: [Duration] = []
    let power = FakePower(), blocker = FakeBlocker(), work: FakeWork
    private(set) lazy var awake = AwakeKeeper(choice, save: { [unowned self] in choice = $0 }, power: power, work: work, blocker: blocker)
    /// As the settings have it.
    var choice = AwakeChoice.off
    private var wakers: [CheckedContinuation<Void, Never>] = []
    private(set) var told = 0, toldOfWork = 0, usesSeen: [Double] = []
    /// How often the hub was told of anything.
    private(set) var heard = 0
    let glows = Wish()
    private(set) lazy var workLevel = WorkLevel(now: { [unowned self] in now }) { [unowned self] in
        toldOfWork += 1
        changes.tell()
    }
    private(set) lazy var loadStore = LoadStore(load, uses: use, now: { [unowned self] in wallNow }) { [unowned self] in
        usesSeen.append($0)
        workLevel.take($0)
    }
    private(set) lazy var strainStore = StrainStore(strain, now: { [unowned self] in now }, sleep: { [unowned self] in await sleep($0) }) { [unowned self] in
        told += 1
        changes.tell()
    }
    private(set) lazy var module = HubModule.load(loadStore, strainStore, CulpritFinder(load, now: { [unowned self] in wallNow }), workLevel, awake, glows: { [glows] in glows.isOn }, changes: changes)

    init(work: FakeWork = FakeWork()) {
        self.work = work
        changes.listener = { [unowned self] in heard += 1 }
    }

    private func sleep(_ time: Duration) async {
        waits.append(time)
        await withCheckedContinuation { wakers.append($0) }
    }

    func pass(_ seconds: Double) {
        now += .seconds(seconds)
        wallNow += .seconds(seconds)
    }

    func wake() {
        wakers.forEach { $0.resume() }
        wakers = []
    }

    func shell(_ surroundings: Surroundings, isContrast: Bool = false, beside neighbours: [HubModule] = []) -> NotchShell<AnyView> {
        let hub = ModuleHub([module] + neighbours)
        let shell = NotchShell(signal: hub.signal, surroundings: surroundings, onClose: { hub.seen() }) { page, dismiss in
            AnyView(HubView(hub: hub, page: page, dismiss: dismiss).environment(\._colorSchemeContrast, isContrast ? .increased : .standard))
        }
        hub.start { shell.show($0) }
        return shell
    }
}

extension LoadSample {
    /// A Mac at work that tells everything.
    static let working: LoadSample = {
        var sample = LoadSample()
        sample.power = .known(ChipPower(processor: 8.24, graphics: 0.31, neuralEngine: 0, memory: 0.8))
        sample.macPower = .known(16.4)
        sample.processor = .known(0.38)
        var fast = CoreKind(name: "Super", count: 4), small = CoreKind(name: "Efficiency", count: 6)
        (fast.use, fast.frequency, small.use, small.frequency) = (.known(0.62), .known(4.58e9), .known(0.21), .known(1.84e9))
        sample.cores = [fast, small]
        sample.graphics = .known(0.18)
        sample.temperature = .known(Temperature(celsius: 74.2, place: .processor))
        sample.memory = .known(Memory(used: 21 << 30 + 300 << 20, total: 32 << 30))
        sample.fans = .known([Fan(turns: 2501, most: 6550)])
        sample.jobs = .known([
            Job(id: .init(process: 10, start: 1), name: "swift-test", project: "notch-hub", share: 2.4),
            Job(id: .init(process: 11, start: 1), name: "Google Chrome", share: 0.61),
            Job(id: .init(process: 0, start: 0), name: "macOS and others", share: 0.42),
        ])
        sample.memoryHolder = .known(MemoryHolder(name: "node", project: "shop", bytes: 7 << 30 + 100 << 20))
        return sample
    }()

    static let choking: LoadSample = {
        var sample = working
        sample.power = .known(ChipPower(processor: 25.3, graphics: 0.1, neuralEngine: 0, memory: 1.6))
        sample.processor = .known(1)
        sample.temperature = .known(Temperature(celsius: 101.8, place: .processor))
        sample.jobs = .known([
            Job(id: .init(process: 10, start: 1), name: "swift-build", project: "a-project-with-a-very-long-name-that-does-not-fit", share: 7.4),
            Job(id: .init(process: 11, start: 1), name: "An app with quite a long name of its own for a Mac", project: "layercrm-monorepo", share: 1.61),
            Job(id: .init(process: 0, start: 0), name: "macOS and others", share: 0.82),
        ])
        return sample
    }()

    /// Without IOReport, the controller and the sensors.
    static let publicOnly: LoadSample = {
        var sample = LoadSample()
        (sample.processor, sample.memory, sample.jobs) = (working.processor, working.memory, working.jobs)
        sample.cores = working.cores.map { kind in
            var kind = kind
            kind.frequency = .missing
            return kind
        }
        return sample
    }()
}
