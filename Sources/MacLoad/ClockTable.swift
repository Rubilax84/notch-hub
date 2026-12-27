import Foundation
import IOKit
import LoadCore

/// How fast the cores run in each of their states. The reports only number the states.
struct ClockTable {
    /// In hertz, the slowest first, one list for each kind of core.
    let steps: [[Double]]

    /// The average over the time the cores were working.
    func frequency(of cores: [StateChange]) -> Figure<Double> {
        guard let first = cores.first else { return .missing }
        guard let count = first.working?.count else { return .pending }
        // Which list belongs to which kind is written nowhere; the number of states tells, unless two have the same.
        let fitting = steps.filter { $0.count == count }
        guard fitting.count == 1, let steps = fitting.first else { return .missing }
        var ticks = 0.0, sum = 0.0
        for core in cores {
            guard let working = core.working, working.count == steps.count else { return .pending }
            for (step, state) in zip(steps, working) {
                ticks += Double(state.ticks)
                sum += Double(state.ticks) * step
            }
        }
        return ticks > 0 ? .known(sum / ticks) : .pending
    }

    static func ofThisMac() -> ClockTable {
        var services: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleARMIODevice"), &services) == KERN_SUCCESS else { return ClockTable(steps: []) }
        defer { IOObjectRelease(services) }
        while case let service = IOIteratorNext(services), service != 0 {
            defer { IOObjectRelease(service) }
            var name = [CChar](repeating: 0, count: 128)
            guard IORegistryEntryGetName(service, &name) == KERN_SUCCESS, strcmp(name, "pmgr") == 0 else { continue }
            var properties: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(service, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS else { continue }
            return ClockTable(properties: properties?.takeRetainedValue() as? [String: Any] ?? [:])
        }
        return ClockTable(steps: [])
    }

    init(steps: [[Double]]) { self.steps = steps }

    init(properties: [String: Any]) {
        steps = properties.compactMap { name, value in
            guard name.wholeMatch(of: /voltage-states\d+-sram/) != nil, let data = value as? Data else { return nil }
            return Self.steps(data)
        }
    }

    /// Pairs of a frequency and a voltage. The frequency is in Hz on older chips and in kHz on newer ones.
    private static func steps(_ data: Data) -> [Double]? {
        let numbers = data.withUnsafeBytes { bytes in
            stride(from: 0, to: bytes.count - 7, by: 8).map { Double(UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: $0, as: UInt32.self))) }
        }
        guard let fastest = numbers.max(), fastest > 0 else { return nil }
        return numbers.map { fastest < 1e8 ? $0 * 1000 : $0 }
    }
}
