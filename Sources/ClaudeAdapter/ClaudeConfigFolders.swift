import Core
import Foundation
import SystemWatch

extension AgentSource {
    public static let claude = AgentSource(name: "Claude")
}

/// Claude's config folders in a home folder: `.claude`, and `.claude-<profile>` for each further login.
public struct ClaudeConfigFolders: Sendable {
    private static let usual = ".claude"
    private static let furtherPrefix = ".claude-"

    let home: URL

    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser) { self.home = home }

    /// All of them, by the path that Claude is given for them.
    public func all() -> [URL] {
        let entries = (try? FileManager.default.contentsOfDirectory(atPath: home.path(percentEncoded: false))) ?? []
        return entries.filter { $0 == Self.usual || $0.hasPrefix(Self.furtherPrefix) }.map { home.appending(path: $0, directoryHint: .isDirectory) }
    }

    /// The folders of sessions in all of them, whether these exist yet or not, and the login that each belongs to.
    /// Whose session is in one that several share by a link cannot be told: it has the names of them all, and so that of none.
    func sessionFolders() -> [URL: String?] {
        // File events tell of nothing under a path with a link in it that leads to a folder not made yet.
        let pairs = all().map { ($0.withoutLinks.appending(path: "sessions", directoryHint: .isDirectory).withoutLinks, profile(of: $0.path)) }
        return Dictionary(pairs) { first, second in [first, second].map { $0 ?? Self.usual }.sorted().joined(separator: " · ") }
    }

    /// What to call the login that uses this folder: `nil` for the usual one, the whole path for a folder elsewhere.
    public func profile(of configFolder: String) -> String? {
        let folder = URL(filePath: configFolder, directoryHint: .isDirectory).standardizedFileURL
        guard !configFolder.isEmpty else { return nil }
        guard folder.deletingLastPathComponent().path == home.standardizedFileURL.path else { return configFolder }
        let name = folder.lastPathComponent
        if name == Self.usual { return nil }
        return name.hasPrefix(Self.furtherPrefix) ? String(name.dropFirst(Self.furtherPrefix.count)) : configFolder
    }
}
