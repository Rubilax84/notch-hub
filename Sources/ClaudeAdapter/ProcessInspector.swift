import Darwin
import Foundation

/// Facts about a running process. `nil` means that there is no such process.
public protocol ProcessInspecting: Sendable {
    func startTime(of processID: Int32) -> Date?
}

public struct SystemProcessInspector: ProcessInspecting {
    public init() {}

    public func startTime(of processID: Int32) -> Date? {
        guard let info = info(processID) else { return nil }
        let start = info.kp_proc.p_un.__p_starttime
        return Date(timeIntervalSince1970: Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000)
    }

    func parent(of processID: Int32) -> Int32? {
        info(processID)?.kp_eproc.e_ppid
    }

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
