import Core
import Foundation

/// Live Claude Code sessions from all given config folders.
public struct ClaudeSessionSource: SessionSource {
    private let readers: [SessionFolderReader]

    public init(configFolders: [URL], processes: any ProcessInspecting = SystemProcessInspector()) {
        readers = configFolders.map {
            SessionFolderReader(folder: $0.appending(path: "sessions", directoryHint: .isDirectory), processes: processes)
        }
    }

    public func snapshots() -> AsyncStream<[Session]> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let scan = LiveScan(readers: readers) { continuation.yield($0) }
            continuation.onTermination = { _ in scan.stop() }
            scan.start()
        }
    }
}

/// Rescans when a session file changes or a session's process ends. All state is confined to `queue`.
private final class LiveScan: @unchecked Sendable {
    private let queue = DispatchQueue(label: "NotchHub.LiveScan", qos: .utility)
    private let readers: [SessionFolderReader]
    private let deliver: @Sendable ([Session]) -> Void
    private var watcher: FolderWatcher?
    private var exits: [Int32: any DispatchSourceProcess] = [:]
    private var known: [URL: Session] = [:]
    private var delivered: [Session]?

    init(readers: [SessionFolderReader], deliver: @escaping @Sendable ([Session]) -> Void) {
        self.readers = readers
        self.deliver = deliver
    }

    func start() {
        queue.async { [self] in
            // Watching starts before the first scan, so that a change between the two is not lost.
            watcher = FolderWatcher(folders: readers.map(\.folder), queue: queue) { [weak self] in self?.scan() }
            scan()
        }
    }

    func stop() {
        queue.async { [self] in
            watcher = nil
            exits.values.forEach { $0.cancel() }
            exits = [:]
        }
    }

    private func scan() {
        known = readers.reduce(into: [:]) { all, reader in
            all.merge(reader.read(previous: known)) { first, _ in first }
        }
        let sessions = known.values.sorted { $0.id < $1.id }
        watchExits(of: Set(sessions.map(\.processID)))
        guard sessions != delivered else { return }
        delivered = sessions
        deliver(sessions)
    }

    /// A killed session leaves its file behind, and no file event tells of it.
    private func watchExits(of processes: Set<Int32>) {
        for gone in Set(exits.keys).subtracting(processes) {
            exits.removeValue(forKey: gone)?.cancel()
        }
        for process in processes where exits[process] == nil {
            let source = DispatchSource.makeProcessSource(identifier: process, eventMask: .exit, queue: queue)
            source.setEventHandler { [weak self] in self?.scan() }
            source.activate()
            exits[process] = source
        }
    }
}
