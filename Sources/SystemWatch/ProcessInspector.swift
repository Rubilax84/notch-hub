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

/// What a process has started that still runs.
public protocol ChildFinding: Sendable {
    func children(of processID: Int32) -> [Int32]
    /// Whether this text stands in one of its arguments. They go no further: what somebody works on may be in them.
    func wasStarted(_ processID: Int32, withArgumentContaining text: String) -> Bool
}

extension SystemProcessInspector: ChildFinding {
    public func children(of processID: Int32) -> [Int32] {
        guard processID > 0 else { return [] }
        var found = [Int32](repeating: 0, count: 256) // a session has about ten; those beyond would only not be looked at
        let count = proc_listchildpids(processID, &found, Int32(found.count * MemoryLayout<Int32>.stride))
        return Array(found.prefix(max(Int(count), 0)))
    }

    public func wasStarted(_ processID: Int32, withArgumentContaining text: String) -> Bool {
        arguments(of: processID) { $0.contains(where: { $0.contains(text) }) } ?? false
    }
}

public protocol CommandFinding: Sendable {
    /// When the latest of the commands began that a process has started and that still run. A command leads a group of processes of its own, so that
    /// all of it can be ended at once; a helper that a program starts for itself stays in the group of that. A program with one of `names` is none,
    /// though it leads a group as well.
    func latestCommand(of processID: Int32, besides names: Set<String>) -> Date?
}

extension SystemProcessInspector: CommandFinding {
    public func latestCommand(of processID: Int32, besides names: Set<String>) -> Date? {
        children(of: processID).compactMap { child in
            info(child).flatMap { info in info.kp_eproc.e_pgid == child && !names.contains(where: info.isCalled) ? Self.start(of: info) : nil }
        }.max()
    }
}

/// The terminal a process is controlled by, as `/dev/ttys003`, and which process it was: its number may be another's by the next look.
public struct ProcessTerminal: Equatable, Sendable {
    public let path: String
    public let started: Date

    public init(path: String, started: Date) { (self.path, self.started) = (path, started) }
}

public protocol TerminalFinding: Sendable {
    /// `nil` when there is no such process, or none that a window could show.
    func terminal(of processID: Int32) -> ProcessTerminal?
}

extension SystemProcessInspector: TerminalFinding {
    public func terminal(of processID: Int32) -> ProcessTerminal? {
        guard let info = info(processID), info.kp_eproc.e_tdev != -1 else { return nil }
        var name = [CChar](repeating: 0, count: 64)
        guard devname_r(info.kp_eproc.e_tdev, S_IFCHR, &name, Int32(name.count)) != nil else { return nil }
        let path = "/dev/" + String(decoding: name.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        return path.wholeMatch(of: /\/dev\/ttys[0-9]+/) == nil ? nil : ProcessTerminal(path: path, started: Self.start(of: info))
    }
}

public protocol VariableFinding: Sendable {
    /// What this variable was when the process was started. `nil` as well where macOS does not tell, as of its own programs.
    func variable(_ name: String, of processID: Int32) -> String?
}

extension SystemProcessInspector: VariableFinding {
    public func variable(_ name: String, of processID: Int32) -> String? { arguments(of: processID) { $0.variable(name) } ?? nil }
}

public struct SystemProcessInspector: ProcessInspecting {
    public init() {}

    public func startTime(of processID: Int32) -> Date? {
        info(processID).map(Self.start)
    }

    public func parent(of processID: Int32) -> Int32? {
        info(processID)?.kp_eproc.e_ppid
    }

    public func wasStarted(_ processID: Int32, withAnyOf words: Set<String>) -> Bool {
        arguments(of: processID) { $0.contains(anyOf: words) } ?? false
    }

    /// `nil` when there are none to be had.
    private func arguments<Answer>(of processID: Int32, _ read: (ProcessArguments) -> Answer) -> Answer? {
        guard processID > 0 else { return nil }
        var name = [CTL_KERN, KERN_PROCARGS2, processID]
        var size = Self.mostArguments
        // The system fills only what there is, so the rest of this costs nothing.
        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: size, alignment: MemoryLayout<Int32>.alignment)
        defer { buffer.deallocate() }
        let isTold = Self.insist(mayTell: { isOurs(processID) }) {
            size = Self.mostArguments
            return sysctl(&name, UInt32(name.count), buffer.baseAddress, &size, nil, 0) == 0 ? 0 : errno
        }
        guard isTold else { return nil }
        return read(ProcessArguments(UnsafeRawBufferPointer(rebasing: buffer[..<size])))
    }

    /// While a process becomes another program (`exec`) the system fails to tell its arguments, for up to 8 ms as seen on a busy Mac. Taken for an
    /// answer, that would make a command that runs none at all. So it is asked again, for about 20 ms at most. `ask` returns an error number.
    static func insist(mayTell: () -> Bool, pause: () -> Void = { usleep(500) }, _ ask: () -> Int32) -> Bool {
        for _ in 0..<40 {
            let error = ask()
            if error == 0 { return true }
            guard error == EIO || error == EINVAL, mayTell() else { return false }
            pause()
        }
        return false
    }

    /// Whether it runs, and for this user. Of another's, as of anything under `sudo`, the system never tells the arguments, with the same error.
    func isOurs(_ processID: Int32) -> Bool { info(processID)?.kp_eproc.e_ucred.cr_uid == geteuid() }

    private static let mostArguments: Int = {
        var name = [CTL_KERN, KERN_ARGMAX], most: Int32 = 0, size = MemoryLayout<Int32>.size
        return sysctl(&name, 2, &most, &size, nil, 0) == 0 && most > 0 ? Int(most) : 1_048_576
    }()

    private static func start(of info: kinfo_proc) -> Date {
        let start = info.kp_proc.p_un.__p_starttime
        return Date(timeIntervalSince1970: Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000)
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
