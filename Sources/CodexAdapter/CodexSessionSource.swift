import Core
import Foundation
import SystemWatch

extension AgentSource {
    public static let codex = AgentSource(name: "Codex")
}

/// Live Codex sessions, by the files that running Codex processes hold open. Codex is not asked anything: a client of its service gives
/// that service its own name, and the user's sessions would carry it.
///
/// Whether it waits for an approval is not in the file: such a session is shown as working.
public struct CodexSessionSource: SessionSource {
    private let watched: WatchedSource

    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser, programs: any RunningPrograms = SystemPrograms()) {
        let folder = home.withoutLinks.appending(path: ".codex", directoryHint: .isDirectory).withoutLinks.appending(path: "sessions", directoryHint: .isDirectory)
        watched = WatchedSource(.codex, folders: [folder.withoutLinks]) { CodexLook(programs: programs) }
    }

    public var source: AgentSource { watched.source }
    public func reports() -> AsyncStream<SourceReport> { watched.reports() }
}
