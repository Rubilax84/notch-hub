import Core
import Foundation
import SystemWatch

/// Live Claude Code sessions from every config folder in the home folder, also from one that is made later.
/// Those that `hub`, this app, has started itself are left out.
public struct ClaudeSessionSource: SessionSource {
    private let folders: ClaudeConfigFolders
    private let processes: any ProcessInspecting
    private let commands: any ChildFinding
    private let hub: Int32

    public init(
        home: URL = FileManager.default.homeDirectoryForCurrentUser, processes: any ProcessInspecting = SystemProcessInspector(),
        commands: any ChildFinding = SystemProcessInspector(),
        hub: Int32 = ProcessInfo.processInfo.processIdentifier
    ) {
        folders = ClaudeConfigFolders(home: home)
        self.processes = processes
        self.commands = commands
        self.hub = hub
    }

    public var source: AgentSource { .claude }

    public func reports() -> AsyncStream<SourceReport> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let scan = LiveScan(folders: folders, processes: processes, commands: CommandWatch(commands), hub: hub) { continuation.yield($0) }
            continuation.onTermination = { _ in scan.stop() }
            scan.start()
        }
    }
}

extension SourceReport {
    init(_ readings: [FolderReading]) {
        self.init(
            readings.flatMap(\.sessions.values), isClosed: readings.contains(where: \.isClosed), isSomeUnreadable: readings.contains { !$0.unreadable.isEmpty }
        )
    }

    /// `isClosed`: the system does not let us in somewhere. `isSomeUnreadable`: a session runs whose file cannot be understood.
    init(_ sessions: [Session], isClosed: Bool = false, isSomeUnreadable: Bool) {
        let sessions = sessions.sorted { ($0.id.value, $0.processID) < ($1.id.value, $1.processID) }
        self = if isClosed {
            .failing(.noAccess, showing: sessions)
        } else if !sessions.isEmpty {
            .sessions(sessions) // some entries may be unreadable: the rest are shown
        } else if isSomeUnreadable {
            .failing(.unreadable)
        } else {
            .nothing
        }
    }
}

/// Decides when to read which folder. All state is confined to `queue`. Nothing here runs unless something has changed.
private final class LiveScan: @unchecked Sendable {
    private let queue = DispatchQueue(label: "NotchHub.LiveScan", qos: .utility)
    private let folders: ClaudeConfigFolders
    private let processes: any ProcessInspecting
    private let hub: Int32
    private let deliver: @Sendable (SourceReport) -> Void
    private var home: EntriesWatcher?
    private var files: FolderWatcher?
    private var exits: ProcessWatcher?
    private var readers: [URL: PacedReader] = [:]
    private var commands: CommandWatch
    private var retryAt: DispatchTime?
    private var delivered: SourceReport?

    init(folders: ClaudeConfigFolders, processes: any ProcessInspecting, commands: CommandWatch, hub: Int32, deliver: @escaping @Sendable (SourceReport) -> Void) {
        self.folders = folders
        self.processes = processes
        self.commands = commands
        self.hub = hub
        self.deliver = deliver
    }

    func start() {
        queue.async { [self] in
            exits = ProcessWatcher(queue: queue) { [weak self] in self?.scan() }
            // Watching starts before the first look, so that a change between the two is not lost.
            home = EntriesWatcher(folder: folders.home, queue: queue) { [weak self] in self?.homeChanged() }
            findFolders()
            scan()
        }
    }

    func stop() {
        queue.async { [self] in (home, files, exits, readers) = (nil, nil, nil, [:]) }
    }

    /// Files come and go in the home folder all the time, Claude's own among them. Only its config folders matter here,
    /// and a folder that could not be read, which may be open now: no event tells of that.
    private func homeChanged() {
        if findFolders() || readers.values.contains(where: \.reading.isFailing) { scan() }
    }

    /// `true` when there are other folders than before.
    @discardableResult
    private func findFolders() -> Bool {
        let profiles = folders.sessionFolders(), found = Set(profiles.keys)
        guard found != Set(readers.keys) else { return false }
        readers = Dictionary(uniqueKeysWithValues: found.map { folder in
            (folder, readers[folder] ?? PacedReader(SessionFolderReader(folder: folder, profile: profiles[folder] ?? nil, processes: processes, hub: hub)))
        })
        files = found.isEmpty ? nil : FolderWatcher(folders: Array(found), queue: queue) { [weak self] in self?.scan() }
        return true
    }

    private func scan() {
        let now = DispatchTime.now()
        var next: DispatchTime?
        for folder in readers.keys {
            if let later = readers[folder]?.read(at: now) { next = min(next ?? later, later) }
        }
        let (readings, end) = commands.follow(readers.values.map(\.reading), at: now)
        if let end { next = min(next ?? end, end) }
        if let next { retry(at: next) }
        exits?.watch(readings.reduce(into: commands.running) { $0.formUnion($1.sessions.values.map(\.processID) + $1.unreadable) })
        let report = SourceReport(readings)
        guard report != delivered else { return }
        delivered = report
        deliver(report)
    }

    /// Something changed while a folder was resting, or a command has just ended: one more look when that pause is over.
    private func retry(at time: DispatchTime) {
        if let retryAt, retryAt <= time { return } // that look will ask for the next one
        retryAt = time
        queue.asyncAfter(deadline: time) { [weak self] in
            guard let self, retryAt == time else { return } // an earlier one has taken its place
            retryAt = nil
            scan()
        }
    }
}
