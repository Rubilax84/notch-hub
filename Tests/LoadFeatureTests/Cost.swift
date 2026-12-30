import AppKit
@testable import HubKit
import LoadCore
@testable import LoadFeature
import MacLoad
@testable import NotchShell
import SwiftUI
import Testing

/// What the module itself costs, on the real display with the real sources. The display has to be awake: one that sleeps does not hold
/// back the frames, and what moves takes all it can get. Then only the time of a turn says something.
/// LOAD_COST=<seconds for each part> swift test -c release -Xswiftc -enable-testing --filter Cost
@MainActor @Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["LOAD_COST"] != nil))
struct Cost {
    private let seconds = Double(ProcessInfo.processInfo.environment["LOAD_COST"] ?? "") ?? 30

    private func measure(_ name: String) async throws {
        func used() -> Double { Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)) / 1e9 }
        try await Task.sleep(for: .seconds(3)) // what is done once is over
        var turns = 0 // of the main loop: while something moves, one for each frame
        let watch = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, 0) { _, _ in turns += 1 }
        CFRunLoopAddObserver(CFRunLoopGetMain(), watch, .commonModes)
        defer { CFRunLoopRemoveObserver(CFRunLoopGetMain(), watch, .commonModes) }
        let before = used(), start = ContinuousClock.now
        try await Task.sleep(for: .seconds(seconds))
        let share = (used() - before) / ((ContinuousClock.now - start) / .seconds(1))
        var info = task_vm_info_data_t(), size = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        _ = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &size) }
        }
        print("MEASURE \(name): \((share * 10000).rounded() / 100)% of a core, \(Int(Double(turns) / seconds)) turns a second, \(info.phys_footprint >> 20) MB, at most \(info.ledger_phys_footprint_peak >> 20) MB so far, load \(StrainSigns.now)")
    }

    @Test func closedAndOpen() async throws {
        let screens = NSScreen.screens.compactMap { Screen($0, windows: []) }.filter { $0.camera != nil }
        try #require(!screens.isEmpty)
        func shell(_ modules: [HubModule]) -> (NotchShell<AnyView>, ModuleHub) {
            let hub = ModuleHub(modules)
            let shell = NotchShell(signal: hub.signal, surroundings: Surroundings(screens: { screens }, pointer: { .zero }, announce: { _ in }), onClose: {}) { page, dismiss in
                AnyView(HubView(hub: hub, page: page, dismiss: dismiss))
            }
            shell.arrange()
            hub.start { shell.show($0) }
            return (shell, hub)
        }
        let (bare, _) = shell([])
        try await measure("closed, no module")
        bare.surfaces.values.forEach { $0.handle(.clicked) }
        try await measure("open, no module")
        bare.surfaces.values.forEach { $0.remove() }

        let (full, hub) = shell([.load(from: MacLoadSource(), uses: MacUseSource(), strains: MacStrainSource(), awake: Bench().awake, glows: { true })])
        try await measure("closed")
        full.surfaces.values.forEach { $0.handle(.clicked) }
        try await measure("open")
        let module = try #require(hub.tiles.first?.module)
        full.surfaces.values.forEach { hub.open(module, in: $0.model.visit) }
        try await measure("open, its page")
        full.displaysChanged(areAwake: false)
        try await measure("open, the displays asleep")
        full.surfaces.values.forEach { $0.handle(.dismissed) }
        try await measure("closed again")
        full.surfaces.values.forEach { $0.remove() }

        let sampling = Task { for await _ in MacLoadSource().samples() {} }
        try await measure("sampling alone")
        sampling.cancel()
    }
}

private extension StrainSigns {
    static var now: Double {
        var load = 0.0
        getloadavg(&load, 1)
        return (load * 10).rounded() / 10
    }
}
