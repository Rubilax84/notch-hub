import Core
import Dispatch
import Foundation

/// What one look at an app's sessions gave.
public struct Look: Sendable {
    public var report: SourceReport
    /// The processes whose end changes it.
    public var processes: Set<Int32>
    /// The processes that change it by starting another one.
    public var parents: Set<Int32>
    /// The files the app writes into without closing them.
    public var files: Set<URL>
    /// Something could not be read just now, as when the app was writing it: worth another look without being told.
    public var isIncomplete: Bool

    public init(_ report: SourceReport, processes: Set<Int32>, parents: Set<Int32> = [], files: Set<URL> = [], isIncomplete: Bool = false) {
        self.report = report
        self.processes = processes
        self.parents = parents
        self.files = files
        self.isIncomplete = isIncomplete
    }
}

/// Looks at the sessions of one app. It may remember what it has read before; it is used on one queue only.
public protocol SessionLooking {
    mutating func look() -> Look
}

/// The sessions of an app that writes them into files: looked at when something changes there, one of its processes ends or somebody says so, and
/// never otherwise.
public struct WatchedSource: SessionSource {
    /// An app that works writes all the time.
    public static let usualGap = 0.5

    public let source: AgentSource
    private let folders: [URL]
    private let gap: Double
    private let news: @Sendable () -> AsyncStream<Void>
    private let looker: @Sendable () -> any SessionLooking

    /// `folders` need not be there yet. Between two looks there are at least `gap` seconds. `news` tells of changes that are in no file.
    public init(
        _ source: AgentSource, folders: [URL], gap: Double = usualGap, news: @escaping @Sendable () -> AsyncStream<Void> = { AsyncStream { $0.finish() } },
        looker: @escaping @Sendable () -> any SessionLooking
    ) {
        self.source = source
        self.folders = folders
        self.gap = gap
        self.news = news
        self.looker = looker
    }

    public func reports() -> AsyncStream<SourceReport> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let looks = PacedLooks(folders: folders, gap: gap, looker: looker) { continuation.yield($0) }
            let hearing = Task { [news] in
                for await _ in news() { looks.tell() }
            }
            continuation.onTermination = { _ in
                hearing.cancel()
                looks.stop()
            }
            looks.start()
        }
    }
}

/// Decides when to look. All state is confined to `queue`.
private final class PacedLooks: @unchecked Sendable {
    /// A process that has just been started has yet to become what it is for.
    private static let settling = 0.2

    private let queue = DispatchQueue(label: "NotchHub.PacedLooks", qos: .utility)
    private let folders: [URL]
    private let gap: Double
    private let makeLooker: @Sendable () -> any SessionLooking
    private let deliver: @Sendable (SourceReport) -> Void
    private var looker: (any SessionLooking)?
    private var entries: FolderWatcher?
    private var files: FileWatcher?
    private var exits: ProcessWatcher?
    private var starts: ProcessWatcher?
    private var pause = GrowingPause()
    private var readyAt = DispatchTime.now()
    private var isDue = false
    private var delivered: SourceReport?

    init(folders: [URL], gap: Double, looker: @escaping @Sendable () -> any SessionLooking, deliver: @escaping @Sendable (SourceReport) -> Void) {
        self.folders = folders
        self.gap = gap
        makeLooker = looker
        self.deliver = deliver
    }

    func start() {
        queue.async { [self] in
            looker = makeLooker()
            exits = ProcessWatcher(queue: queue) { [weak self] in self?.changed() }
            starts = ProcessWatcher(queue: queue, for: .fork) { [weak self] in self?.childStarted() }
            // Watching starts before the first look, so that a change between the two is not lost.
            files = FileWatcher(queue: queue) { [weak self] in self?.changed() }
            entries = FolderWatcher(folders: folders, queue: queue) { [weak self] in self?.changed() }
            look()
        }
    }

    func stop() {
        queue.async { [self] in (looker, entries, files, exits, starts) = (nil, nil, nil, nil, nil) }
    }

    /// From any thread.
    func tell() { queue.async { [self] in changed() } }

    /// Only then is it a change, also where a look was due before: that one may have come too early for it.
    private func childStarted() {
        queue.asyncAfter(deadline: .now() + Self.settling) { [weak self] in self?.changed() }
    }

    /// However much changes, one look is enough, and the last change is never left out.
    private func changed() {
        guard looker != nil, !isDue else { return }
        guard DispatchTime.now() < readyAt else { return look() }
        isDue = true
        queue.asyncAfter(deadline: readyAt) { [weak self] in
            self?.isDue = false
            self?.look()
        }
    }

    private func look() {
        guard let latest = looker?.look() else { return }
        let rest = pause.after(isFailing: latest.isIncomplete)
        readyAt = .now() + max(gap, rest ?? 0)
        exits?.watch(latest.processes)
        starts?.watch(latest.parents)
        files?.watch(latest.files)
        if latest.report != delivered {
            delivered = latest.report
            deliver(latest.report)
        }
        if rest != nil { changed() }
    }
}
