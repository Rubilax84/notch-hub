import Core
import Foundation
import SystemWatch

extension AgentSource {
    public static let antigravity = AgentSource(name: "Antigravity")
}

/// Live conversations of the Antigravity CLI: which are open, by the files its processes hold, and how they are, from its own list.
public struct AntigravitySessionSource: SessionSource {
    private let watched: WatchedSource

    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser, programs: any RunningPrograms = SystemPrograms()) {
        let folder = home.withoutLinks.appending(path: ".gemini", directoryHint: .isDirectory).withoutLinks
            .appending(path: "antigravity-cli", directoryHint: .isDirectory).withoutLinks
        watched = WatchedSource(.antigravity, folders: [folder]) { AntigravityLook(programs: programs) }
    }

    public var source: AgentSource { watched.source }
    public func reports() -> AsyncStream<SourceReport> { watched.reports() }
}
