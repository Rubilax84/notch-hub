import Core
import Foundation
import SystemWatch

extension AgentSource {
    public static let codex = AgentSource(name: "Codex")
}

/// Live Codex sessions, by the files that running Codex processes hold open. Codex is not asked anything: a client of its service gives
/// that service its own name, and the user's sessions would carry it.
///
/// That it waits for an approval is not in the files. Its hook tells of that: `asks`.
public struct CodexSessionSource: SessionSource {
    private let watched: WatchedSource

    /// `stopped` hears of each turn that ends by an error.
    public init(
        home: URL = FileManager.default.homeDirectoryForCurrentUser, programs: any RunningPrograms = SystemPrograms(), asks: CodexAsks = CodexAsks(),
        stopped: @escaping @Sendable (TurnStop) -> Void = { _ in }
    ) {
        let folder = home.withoutLinks.appending(path: ".codex", directoryHint: .isDirectory).withoutLinks.appending(path: "sessions", directoryHint: .isDirectory)
        watched = WatchedSource(.codex, folders: [folder.withoutLinks], news: { asks.news() }) { CodexLook(programs: programs, asks: asks, stopped: stopped) }
    }

    public var source: AgentSource { watched.source }
    public func reports() -> AsyncStream<SourceReport> { watched.reports() }
}
