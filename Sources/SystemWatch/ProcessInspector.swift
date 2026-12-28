import Darwin
import Foundation

/// Facts about a running process. `nil` means that there is no such process.
public protocol ProcessInspecting: Sendable {
    func startTime(of processID: Int32) -> Date?
    func parent(of processID: Int32) -> Int32?
    /// Whether it was started with one of these words, each a whole argument. The arguments go no further: a question to Claude may be in them.
    func wasStarted(_ processID: Int32, withAnyOf words: Set<String>) -> Bool
}

extension ProcessInspecting {
    /// The process, the one that started it, and so on up to `launchd`, which is not told. Each is looked up only when it is
    /// asked for. The end is certain: a parent may be gone, and an id that is used again could close a ring.
    public func lineage(of processID: Int32) -> PrefixSequence<UnfoldFirstSequence<Int32>> {
        sequence(first: processID) { child in parent(of: child).flatMap { $0 > 1 ? $0 : nil } }.prefix(32)
    }
}

public struct SystemProcessInspector: ProcessInspecting {
    public init() {}

    public func startTime(of processID: Int32) -> Date? {
        guard let info = info(processID) else { return nil }
        let start = info.kp_proc.p_un.__p_starttime
        return Date(timeIntervalSince1970: Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000)
    }

    public func parent(of processID: Int32) -> Int32? {
        info(processID)?.kp_eproc.e_ppid
    }

    public func wasStarted(_ processID: Int32, withAnyOf words: Set<String>) -> Bool {
        guard processID > 0 else { return false }
        var name = [CTL_KERN, KERN_PROCARGS2, processID]
        var size = Self.mostArguments
        // The system fills only what there is, so the rest of this costs nothing.
        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: size, alignment: MemoryLayout<Int32>.alignment)
        defer { buffer.deallocate() }
        guard sysctl(&name, UInt32(name.count), buffer.baseAddress, &size, nil, 0) == 0 else { return false }
        return ProcessArguments(UnsafeRawBufferPointer(rebasing: buffer[..<size])).contains(anyOf: words)
    }

    private static let mostArguments: Int = {
        var name = [CTL_KERN, KERN_ARGMAX], most: Int32 = 0, size = MemoryLayout<Int32>.size
        return sysctl(&name, 2, &most, &size, nil, 0) == 0 && most > 0 ? Int(most) : 1_048_576
    }()

    private func info(_ processID: Int32) -> kinfo_proc? {
        guard processID > 0 else { return nil }
        var name = [CTL_KERN, KERN_PROC, KERN_PROC_PID, processID]
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        guard sysctl(&name, UInt32(name.count), &info, &size, nil, 0) == 0, size > 0,
              Int32(info.kp_proc.p_stat) != SZOMB else { return nil }
        return info
    }
}
