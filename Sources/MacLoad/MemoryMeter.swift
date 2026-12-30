import Darwin
import LoadCore

/// Memory in use, counted as Activity Monitor does: of apps, wired and compressed.
struct MemoryMeter: Instrument {
    private let memory: () -> Memory?

    init(memory: @escaping () -> Memory? = Self.ofThisMac) { self.memory = memory }

    func read(into sample: inout LoadSample, at time: Double) {
        if let memory = memory() { sample.memory = .known(memory) }
    }

    static func ofThisMac() -> Memory? {
        var pages = vm_statistics64()
        var size = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let result = withUnsafeMutablePointer(to: &pages) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) { host_statistics64(host, HOST_VM_INFO64, $0, &size) }
        }
        guard result == KERN_SUCCESS, let total = Sysctl.number("hw.memsize") else { return nil }
        let apps = UInt64(pages.internal_page_count) - min(UInt64(pages.purgeable_count), UInt64(pages.internal_page_count))
        let used = apps + UInt64(pages.wire_count) + UInt64(pages.compressor_page_count)
        return Memory(used: used * UInt64(getpagesize()), total: UInt64(total), pressure: .ofThisMac())
    }
}
