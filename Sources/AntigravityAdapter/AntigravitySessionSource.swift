import Core
import Foundation
import SystemWatch

extension AgentSource {
    public static let antigravity = AgentSource(name: "Antigravity")
}

/// Live conversations of the Antigravity CLI: which are open, by the files its processes hold, and how they are, from its own list.
public struct AntigravitySessionSource: SessionSource {
    private let watched: WatchedSource

    /// `stopped` hears of each turn that ends by an error.
    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser, programs: any RunningPrograms = SystemPrograms(), stopped: @escaping @Sendable (TurnStop) -> Void = { _ in }) {
        let folder = home.withoutLinks.appending(path: ".gemini", directoryHint: .isDirectory).withoutLinks
            .appending(path: "antigravity-cli", directoryHint: .isDirectory).withoutLinks
        watched = WatchedSource(.antigravity, folders: [folder]) { AntigravityLook(programs: programs, stopped: stopped) }
    }

    public var source: AgentSource { watched.source }
    public func reports() -> AsyncStream<SourceReport> { watched.reports() }
}
