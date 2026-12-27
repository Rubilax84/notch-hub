import Foundation

/// Claude's config folders in a home folder: `.claude`, and `.claude-<profile>` for each further login.
public enum ClaudeConfigFolders {
    public static func find(in home: URL) -> [URL] {
        let entries = (try? FileManager.default.contentsOfDirectory(at: home, includingPropertiesForKeys: nil)) ?? []
        return entries
            .filter { $0.lastPathComponent == ".claude" || $0.lastPathComponent.hasPrefix(".claude-") }
            .filter { FileManager.default.fileExists(atPath: $0.appending(path: "sessions").path(percentEncoded: false)) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}
