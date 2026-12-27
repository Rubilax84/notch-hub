import Darwin
import Foundation

/// Whom the head of a process group has started, and whom they have, also those that have left the group.
///
/// Whoever is told here is killed, so when in doubt it is nobody.
struct Descendants {
    private let head: pid_t
    private let folder: stat
    /// `nil` when macOS does not tell where processes come from.
    private var kinship: Kinship?

    /// To be made while the head has not been let go. `folder` is the one it was started in.
    init(of head: pid_t, in folder: URL) {
        self.head = head
        var facts = stat()
        _ = stat(folder.path(percentEncoded: false), &facts)
        self.folder = facts
        kinship = ProcessOrigin(of: head).map { Kinship(of: $0.own) }
    }

    /// Those that were not told of before. When there is nobody new, all are known, unless one of them goes on starting others.
    mutating func more() -> [pid_t] {
        let group = Set(Self.list(UInt32(PROC_PGRP_ONLY), UInt32(head)))
        let all = Self.list(UInt32(PROC_UID_ONLY), getuid()).compactMap(ProcessOrigin.init)
        return kinship?.newcomers(among: all) { [folder] in group.contains($0.id) || $0.works(in: folder) } ?? []
    }

    private static func list(_ kind: UInt32, _ of: UInt32) -> [pid_t] {
        let size = Int32(MemoryLayout<pid_t>.size), room = max(proc_listpids(kind, of, nil, 0) / size, 0) + 64 // some may be started in between
        var all = [pid_t](repeating: 0, count: Int(room))
        return Array(all[..<Int(max(proc_listpids(kind, of, &all, room * size) / size, 0))])
    }
}

/// The rule by which one process belongs to another. It only looks at what it is given, so it can be tried without any process.
///
/// The kernel keeps for each process who has started it, whoever has taken it over since. Where one in between is over already, its
/// group or its folder still tells. Whoever has left all of these has made itself a daemon, to serve others as well, and does not belong.
struct Kinship {
    private let head: UInt64
    private var known: Set<UInt64>

    init(of head: UInt64) { (self.head, known) = (head, [head]) }

    /// `isBound` tells of the group and the folder. Whoever was there before the head is never told, whatever else is said of it.
    mutating func newcomers(among all: [ProcessOrigin], isBound: (ProcessOrigin) -> Bool) -> [pid_t] {
        all.filter { $0.own > head }
            .sorted { $0.own < $1.own } // whoever starts another comes before it
            .filter { (known.contains($0.starter) || isBound($0)) && known.insert($0.own).inserted }
            .map(\.id)
    }
}

/// Where a process comes from. Process ids are used again, the numbers here are not, and grow.
struct ProcessOrigin {
    let id: pid_t
    let own: UInt64, starter: UInt64

    init(id: pid_t, own: UInt64, starter: UInt64) { (self.id, self.own, self.starter) = (id, own, starter) }

    /// `nil` when the process is gone, or macOS does not tell. The name of this question is not in the public headers.
    init?(of process: pid_t) {
        let question: Int32 = 17 // PROC_PIDUNIQIDENTIFIERINFO
        let isAlsoOver: UInt64 = 1 // as long as nobody has taken notice of its end
        var answer = [UInt64](repeating: 0, count: 7)
        let size = Int32(answer.count * MemoryLayout<UInt64>.size)
        guard proc_pidinfo(process, question, isAlsoOver, &answer, size) == size else { return nil }
        self.init(id: process, own: answer[2], starter: answer[3])
    }

    func works(in folder: stat) -> Bool {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.stride)
        guard folder.st_ino != 0, proc_pidinfo(id, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return false }
        let place = info.pvi_cdir.vip_vi.vi_stat
        return place.vst_ino == folder.st_ino && place.vst_dev == UInt32(bitPattern: folder.st_dev)
    }
}
