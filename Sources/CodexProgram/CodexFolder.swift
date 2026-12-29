import Foundation
import Programs

/// Where Codex keeps what belongs to its one login. Only looked at.
public struct CodexFolder: Sendable {
    private let folder: URL

    public init(home: URL) { folder = home.appending(path: ".codex") }

    /// Codex would make it by being started, so whoever has never used it is left alone.
    public var isThere: Bool { FileManager.default.fileExists(atPath: folder.path) }

    /// It puts each session into a folder for the day it was begun on.
    public var isInUse: Bool {
        let calendar = Calendar(identifier: .gregorian)
        return (0...RecentUse.days).contains { days in
            guard let day = calendar.date(byAdding: .day, value: -days, to: .now) else { return false }
            let parts = calendar.dateComponents([.year, .month, .day], from: day)
            let path = String(format: "sessions/%04d/%02d/%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
            return FileManager.default.fileExists(atPath: folder.appending(path: path).path)
        }
    }
}
