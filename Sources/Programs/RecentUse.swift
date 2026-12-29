import Foundation

/// Whether somebody works with an agent. One that only lies on this Mac, or was tried once, is neither offered nor asked.
/// Of the files only the names and dates are looked at.
public enum RecentUse {
    /// One without a session for so long is not in use.
    public static let days = 30

    public static func wrote(_ file: URL, now: Date = .now) -> Bool {
        let changed = try? FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))[.modificationDate] as? Date
        return changed.map { now.timeIntervalSince($0) < TimeInterval(days * 24 * 60 * 60) } ?? false
    }

    /// Stops at the first file that is new enough, so only an agent out of use has all of them looked at.
    public static func wrote(in folder: URL, ending: String = "", now: Date = .now) -> Bool {
        names(in: folder).contains { $0.hasSuffix(ending) && wrote(folder.appending(path: $0), now: now) }
    }

    public static func names(in folder: URL) -> [String] { (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? [] }
}
