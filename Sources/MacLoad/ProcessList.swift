import Darwin

/// A process as the kernel tells of it at one moment. One that is over is still among them until its parent takes notice.
struct ProcessFacts: Equatable {
    var id: Int32
    /// In microseconds since 1970. Process ids are used again, a start is not.
    var start: UInt64
    var parent: Int32
    /// The app macOS runs it for, if it is a helper that macOS itself has started.
    var owner: Int32?
    /// A shell puts what it starts into a session of its own, or an app does it. 1 for whatever belongs to no such session.
    var session: Int32
    /// The first 16 characters of its name.
    var command: String
    /// Time on the processor in seconds: its own, and that of the children that have ended. They pass theirs on as they end.
    var time: Double
    var childTime: Double
    /// In bytes, as Activity Monitor counts it.
    var memory: UInt64 = 0

    var total: Double { time + childTime }
}

/// The user's processes. The kernel does not tell how busy those of others are.
final class ProcessList {
    /// Tells for which app macOS runs a helper. Private; without it such a helper stands for itself.
    private let owner: (@convention(c) (Int32) -> Int32)?
    private var helpers: [Int32: (start: UInt64, owner: Int32)] = [:]

    init(library: String = "/usr/lib/libSystem.B.dylib") {
        owner = try? PrivateLibrary(library).function("responsibility_get_pid_responsible_for_pid")
    }

    /// `nil` when macOS does not say.
    func read() -> [ProcessFacts]? {
        guard let all = Self.all() else { return nil }
        let me = getuid()
        var facts: [ProcessFacts] = []
        for info in all where info.kp_eproc.e_ucred.cr_uid == me && info.kp_proc.p_pid > 0 {
            let id = info.kp_proc.p_pid
            var usage = rusage_info_v4()
            let result = withUnsafeMutablePointer(to: &usage) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(id, RUSAGE_INFO_V4, $0) }
            }
            guard result == 0 else { continue }
            let began = info.kp_proc.p_un.__p_starttime
            facts.append(ProcessFacts(
                id: id, start: UInt64(began.tv_sec) * 1_000_000 + UInt64(began.tv_usec),
                parent: info.kp_eproc.e_ppid, session: max(getsid(id), 1), command: Self.command(info.kp_proc.p_comm),
                time: Double(usage.ri_user_time + usage.ri_system_time) * secondsPerTick,
                childTime: Double(usage.ri_child_user_time + usage.ri_child_system_time) * secondsPerTick,
                memory: usage.ri_phys_footprint
            ))
        }
        assignHelpers(in: &facts)
        return facts
    }

    /// Helpers like those that draw the pages of Safari are started by the system, each in a session of its own.
    private func assignHelpers(in facts: inout [ProcessFacts]) {
        guard let owner else { return }
        var known: [Int32: (start: UInt64, owner: Int32)] = [:]
        for index in facts.indices where facts[index].parent == 1 && facts[index].session == facts[index].id {
            let process = facts[index]
            let entry = helpers[process.id].flatMap { $0.start == process.start ? $0 : nil } ?? (
                start: process.start, owner: Self.path(of: process.id)?.contains(".xpc/") == true ? owner(process.id) : 1
            )
            known[process.id] = entry
            if entry.owner > 1, entry.owner != process.id { facts[index].owner = entry.owner }
        }
        helpers = known
    }

    private static func all() -> [kinfo_proc]? {
        var name = [CTL_KERN, KERN_PROC, KERN_PROC_ALL], size = 0
        guard sysctl(&name, 3, nil, &size, nil, 0) == 0 else { return nil }
        // Some may be started in between.
        let stride = MemoryLayout<kinfo_proc>.stride, room = size / stride + 64
        size = room * stride
        let all = [kinfo_proc](unsafeUninitializedCapacity: room) { buffer, count in
            count = sysctl(&name, 3, buffer.baseAddress, &size, nil, 0) == 0 ? size / stride : 0
        }
        return all.isEmpty ? nil : all
    }

    private static func command(_ name: some Any) -> String {
        withUnsafeBytes(of: name) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }

    static func path(of id: Int32) -> String? {
        var path = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(id, &path, UInt32(path.count))
        return length > 0 ? String(decoding: path.prefix(Int(length)), as: UTF8.self) : nil
    }

    /// The folder it works in.
    static func folder(of id: Int32) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.stride)
        guard proc_pidinfo(id, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let folder = command(info.pvi_cdir.vip_path)
        return folder.isEmpty ? nil : folder
    }
}
