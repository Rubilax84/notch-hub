import Darwin
import Foundation

/// A process of this user, as far as it matters for whose session is alive.
public struct RunningProgram: Equatable, Sendable {
    public let id: Int32
    /// It was started in a terminal, or in something that acts as one.
    public let hasTerminal: Bool
    /// Whoever started it is gone or never was there: it serves in the background on its own.
    public let isOnItsOwn: Bool
    public let started: Date

    public init(id: Int32, hasTerminal: Bool, isOnItsOwn: Bool = false, started: Date) {
        self.id = id
        self.hasTerminal = hasTerminal
        self.isOnItsOwn = isOnItsOwn
        self.started = started
    }
}

public protocol RunningPrograms: Sendable {
    /// Those of this user that have this name, without what the hub has started itself.
    func running(_ name: String) -> [RunningProgram]
    /// The files a process holds open, by their paths.
    func openFiles(of processID: Int32) -> [URL]
}

extension kinfo_proc {
    /// Whether its program has this name. Of a longer one the system keeps the first 16 letters.
    func isCalled(_ name: String) -> Bool {
        withUnsafeBytes(of: kp_proc.p_comm) { $0.prefix { $0 != 0 }.elementsEqual(name.utf8.prefix(Int(MAXCOMLEN))) }
    }
}

public struct SystemPrograms: RunningPrograms {
    private let hub: Int32

    public init(hub: Int32 = ProcessInfo.processInfo.processIdentifier) { self.hub = hub }

    public func running(_ name: String) -> [RunningProgram] {
        let all = Self.ownProcesses()
        let parents = Dictionary(all.map { ($0.kp_proc.p_pid, $0.kp_eproc.e_ppid) }, uniquingKeysWith: { first, _ in first })
        return all.compactMap { info in
            let id = info.kp_proc.p_pid
            guard info.isCalled(name), Int32(info.kp_proc.p_stat) != SZOMB, !isFromHub(id, parents) else { return nil }
            let start = info.kp_proc.p_un.__p_starttime
            return RunningProgram(
                id: id, hasTerminal: info.kp_eproc.e_tdev != -1, isOnItsOwn: info.kp_eproc.e_ppid <= 1,
                started: Date(timeIntervalSince1970: Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000)
            )
        }
    }

    public func openFiles(of processID: Int32) -> [URL] {
        let room = proc_pidinfo(processID, PROC_PIDLISTFDS, 0, nil, 0)
        guard room > 0 else { return [] }
        let size = MemoryLayout<proc_fdinfo>.stride
        var entries = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(room) / size)
        let filled = proc_pidinfo(processID, PROC_PIDLISTFDS, 0, &entries, Int32(entries.count * size))
        guard filled > 0 else { return [] }
        return entries.prefix(Int(filled) / size).filter { $0.proc_fdtype == UInt32(PROX_FDTYPE_VNODE) }.compactMap { entry in
            var info = vnode_fdinfowithpath()
            let whole = Int32(MemoryLayout<vnode_fdinfowithpath>.size)
            guard proc_pidfdinfo(processID, entry.proc_fd, PROC_PIDFDVNODEPATHINFO, &info, whole) == whole else { return nil }
            let path = withUnsafeBytes(of: info.pvip.vip_path) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            return path.isEmpty ? nil : URL(filePath: path, directoryHint: .notDirectory)
        }
    }

    /// A ring of parents cannot be in one listing, but the listing is not made in one moment.
    private func isFromHub(_ process: Int32, _ parents: [Int32: Int32]) -> Bool {
        sequence(first: process) { parents[$0] }.prefix(32).dropFirst().contains(hub)
    }

    private static func ownProcesses() -> [kinfo_proc] {
        var name = [CTL_KERN, KERN_PROC, KERN_PROC_UID, Int32(bitPattern: getuid())], size = 0
        guard sysctl(&name, 4, nil, &size, nil, 0) == 0 else { return [] }
        let stride = MemoryLayout<kinfo_proc>.stride
        // Some may begin between the two calls.
        var all = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 32)
        size = all.count * stride
        guard sysctl(&name, 4, &all, &size, nil, 0) == 0 else { return [] }
        return Array(all.prefix(size / stride))
    }
}
