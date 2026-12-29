import Foundation
import IOKit.pwr_mgt
import KeepAwake
@testable import MacPower
import Testing
import TestSupport

struct PowerWordsTests {
    private func battery(_ charge: Int, of most: Int = 100, type: String = "InternalBattery") -> [String: Any] {
        ["Type": type, "Current Capacity": charge, "Max Capacity": most, "Name": "x"]
    }

    @Test func aBatteryOrTheMains() {
        #expect(PowerState(provider: "Battery Power", sources: [battery(19)]) == PowerState(isOnMains: false, charge: 19))
        #expect(PowerState(provider: "AC Power", sources: [battery(80)]) == PowerState(isOnMains: true, charge: 80))
        #expect(PowerState(provider: "UPS Power", sources: [battery(40, type: "UPS")]) == PowerState(isOnMains: false, charge: 40), "it runs down as well")
        #expect(PowerState(provider: "Battery Power", sources: [battery(2500, of: 5000)]).charge == 50)
    }

    @Test func theLowestOfSeveralCounts() {
        #expect(PowerState(provider: "Battery Power", sources: [battery(90, type: "UPS"), battery(12)]).charge == 12)
    }

    @Test func whatIsNotToldIsLeftOut() {
        #expect(PowerState(provider: "AC Power", sources: []) == PowerState(isOnMains: true, charge: nil))
        #expect(PowerState(provider: nil, sources: []) == PowerState(isOnMains: true, charge: nil))
        #expect(PowerState(provider: "Battery Power", sources: [["Type": "InternalBattery"], battery(5, of: 0), battery(3, type: "Accessory Source")]).charge == nil)
    }
}

struct MacPowerSourceTests {
    /// A Mac whose power a test sets.
    private final class Mac: @unchecked Sendable { // behind the lock
        private let lock = NSLock()
        private var now = PowerState(isOnMains: true, charge: 80)
        private var onNotice: (@Sendable () -> Void)?
        private var count = 0

        var reads: Int { lock.withLock { count } }
        var isWatched: Bool { lock.withLock { onNotice != nil } }

        func set(_ state: PowerState) {
            lock.withLock { () -> (@Sendable () -> Void)? in
                now = state
                return onNotice
            }?()
        }

        var system: MacPowerSource.System {
            .init(state: { self.lock.withLock { self.count += 1; return self.now } }, notices: { onNotice in
                self.lock.withLock { self.onNotice = onNotice }
                return Watch(mac: self)
            })
        }

        private final class Watch: Sendable {
            let mac: Mac
            init(mac: Mac) { self.mac = mac }
            deinit { mac.lock.withLock { mac.onNotice = nil } }
        }
    }

    @Test func tellsAtOnceThenEachChangeAndLetsGoOfTheNotices() async {
        let mac = Mac()
        let read = Task { () -> [Int?] in
            var charges: [Int?] = []
            for await state in MacPowerSource(system: mac.system).states() {
                charges.append(state.charge)
                if charges.count == 2 { break }
                mac.set(state) // a notice without a change
                while mac.reads < 2 { await Task.yield() }
                mac.set(PowerState(isOnMains: false, charge: 79))
            }
            return charges
        }
        #expect(await read.value == [80, 79])
        #expect(await eventually { !mac.isWatched })
    }

    /// This very Mac, whatever it runs on.
    @Test func thisMacTellsWhatItRunsOn() async {
        for await state in MacPowerSource().states() {
            #expect(state.charge.map { (0...100).contains($0) } != false)
            break
        }
    }
}

/// The real request to this Mac, for a moment. It changes no setting, and macOS forgets it with the process of the tests.
struct MacSleepBlockerTests {
    /// What macOS says that this process holds, by the kind and the reason.
    private func held(_ reason: String) -> [String] {
        var all: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&all) == kIOReturnSuccess, let mine = (all?.takeRetainedValue() as? [Int32: [[String: Any]]])?[getpid()] else { return [] }
        return mine.filter { $0[kIOPMAssertionNameKey] as? String == reason }.compactMap { $0[kIOPMAssertionTypeKey] as? String }
    }

    @Test func holdsForAsLongAsTheBlockIsKept() {
        let reason = "Notch Hub: a test, \(UUID().uuidString)"
        var block = MacSleepBlocker().block(reason)
        #expect(block != nil && held(reason) == ["PreventUserIdleSystemSleep"], "the display may still go dark")
        block = nil
        #expect(held(reason).isEmpty)
    }
}
