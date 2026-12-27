import Darwin
import LoadCore

/// What a core has done since the Mac was started, in ticks.
struct CoreTicks: Equatable {
    var busy: UInt64
    var idle: UInt64

    /// `nil` when macOS does not say.
    static func ofAllCores() -> [CoreTicks]? {
        var count: natural_t = 0, info: processor_info_array_t?, size: mach_msg_type_number_t = 0
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &count, &info, &size) == KERN_SUCCESS, let info else { return nil }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(size) * vm_size_t(MemoryLayout<integer_t>.stride)) }
        return (0..<Int(count)).map { core in
            func ticks(_ state: Int32) -> UInt64 { UInt64(UInt32(bitPattern: info[core * Int(CPU_STATE_MAX) + Int(state)])) }
            return CoreTicks(busy: ticks(CPU_STATE_USER) + ticks(CPU_STATE_SYSTEM) + ticks(CPU_STATE_NICE), idle: ticks(CPU_STATE_IDLE))
        }
    }
}

/// How busy the cores are: all of them, and each kind.
struct CoreMeter: Instrument {
    private let kinds: [CoreLayout.Kind]
    private let ticks: () -> [CoreTicks]?
    private var last: (ticks: [CoreTicks], time: Double)?

    init(kinds: [CoreLayout.Kind] = CoreLayout.kinds(), ticks: @escaping () -> [CoreTicks]? = CoreTicks.ofAllCores) {
        self.kinds = kinds
        self.ticks = ticks
    }

    mutating func read(into sample: inout LoadSample, at time: Double) {
        guard let now = ticks(), !now.isEmpty else { return last = nil }
        let before = last.flatMap { time - $0.time <= longestInterval && $0.ticks.count == now.count ? $0.ticks : nil }
        last = (now, time)
        sample.processor = Self.use(of: now.indices, from: before, to: now)
        sample.cores = kinds.filter { $0.cores.allSatisfy(now.indices.contains) }.map { kind in
            var result = CoreKind(name: kind.name, count: kind.cores.count)
            result.use = Self.use(of: kind.cores, from: before, to: now)
            return result
        }
    }

    private static func use(of cores: some Sequence<Int>, from before: [CoreTicks]?, to now: [CoreTicks]) -> Figure<Double> {
        guard let before else { return .pending }
        var busy: UInt64 = 0, all: UInt64 = 0
        for core in cores {
            // A counter that has started anew says nothing about this second.
            guard now[core].busy >= before[core].busy, now[core].idle >= before[core].idle else { return .pending }
            busy += now[core].busy - before[core].busy
            all += now[core].busy - before[core].busy + now[core].idle - before[core].idle
        }
        return all > 0 ? .known(Double(busy) / Double(all)) : .pending
    }
}
