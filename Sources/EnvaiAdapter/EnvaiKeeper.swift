import Foundation
import Programs
import Quarantine
import SystemWatch
import Transport

/// envai's quarantine. envai does all of it itself; the hub starts it and never touches its files.
public struct EnvaiKeeper: QuarantineKeeper {
    /// envai waits up to 15 s for a run of its watch to end.
    private static let patience = Duration.seconds(30)

    private let programs: LocalPrograms
    private let helper: URL?
    private let door: AskingDoor
    private let home: URL

    /// `helper` is what envai is to ask through, `nil` when it is not there. `canShow`: whether the hub is anywhere on the screen.
    public init(programs: LocalPrograms = LocalPrograms(), helper: URL?, meetingIn folder: SocketFolder, canShow: @escaping @Sendable () async -> Bool) {
        self.programs = programs
        self.helper = helper
        home = programs.home.withoutLinks
        door = AskingDoor(in: folder, home: programs.home.plainPath, canShow: canShow)
    }

    public var isHere: Bool { programs.find("envai") != nil }

    public func look() async -> QuarantineShelf? {
        guard let printed = await run(["watch", "--json"], within: .seconds(10)), let listing = EnvaiListing(printed) else { return nil }
        let home = programs.home.plainPath
        return QuarantineShelf(
            things: listing.quarantine.map { QuarantinedThing($0, home: home) }, left: listing.left.map { LeftThing($0, home: home) },
            puttingBack: puttingBack(listing.asker)
        )
    }

    public func events() -> AsyncStream<QuarantineEvent> {
        AsyncStream { continuation in
            let folder = home.appending(path: ".config/envai", directoryHint: .isDirectory).withoutLinks
            // Not the whole of it: envai writes there all the time.
            let places = ["scan/quarantine", "asker"].map { folder.appending(path: $0, directoryHint: .isDirectory) }
            let watcher = Watcher(places) { continuation.yield(.changed) }
            let answering = Task { [door] in await door.answer { continuation.yield(.notice) } }
            continuation.onTermination = { _ in
                answering.cancel()
                watcher.stop()
            }
        }
    }

    public func putBack(_ thing: QuarantinedThing) async -> Bool {
        await door.wanting(thing) { await run(["watch", "restore", thing.id], within: Self.patience) != nil }
    }

    private func run(_ arguments: [String], within limit: Duration) async -> Data? {
        guard let envai = programs.find("envai") else { return nil }
        return await ProgramCall(envai, arguments, environment: programs.environment(for: envai), within: limit).answer()
    }

    private func puttingBack(_ asker: EnvaiListing.Asker?) -> PuttingBack {
        guard let helper, door.isOpen else { return .impossible }
        if let asker, asker.isAsLet, asker.from == helper.withoutLinks.plainPath { return .possible }
        return .needs(command: "envai asker on '\(helper.plainPath.replacing("'", with: #"'\''"#))'")
    }
}

extension EnvaiKeeper: StartKeeper {
    public func starts() -> AsyncStream<StartEvent> { door.desk.starts() }
    public func answer(_ id: StoppedStart.ID, isTrusted: Bool) async { await door.desk.answer(id, with: AskingDoor.answer(isTrusted)) }
}

/// `FolderWatcher` belongs to one queue; this one can be let go of from anywhere.
private final class Watcher: @unchecked Sendable { // `watcher` is touched on `queue` only
    private let queue = DispatchQueue(label: "NotchHub.EnvaiKeeper", qos: .utility)
    private var watcher: FolderWatcher?

    init(_ folders: [URL], onChange: @escaping @Sendable () -> Void) {
        queue.async { self.watcher = FolderWatcher(folders: folders, queue: self.queue, onChange: onChange) }
    }

    func stop() { queue.async { self.watcher = nil } }
}

private extension URL {
    var plainPath: String {
        let path = path(percentEncoded: false)
        return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }
}
