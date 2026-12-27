import Core
import Foundation

/// `sessions/<pid>.json`, as Claude Code 2.1 writes it. The format is undocumented,
/// so everything beyond the identity of the session is optional.
struct SessionFile: Decodable {
    let pid: Int32
    let sessionId: String
    let cwd: String
    let name: String?
    let status: String?
    let procStart: String?
    let startedAt: Double?
    let updatedAt: Double?
    let statusUpdatedAt: Double?

    var session: Session {
        let folder = URL(filePath: cwd, directoryHint: .isDirectory)
        let title = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let milliseconds = statusUpdatedAt ?? updatedAt ?? startedAt ?? 0
        return Session(
            id: sessionId,
            name: title.isEmpty ? folder.lastPathComponent : title,
            folder: folder,
            activity: activity,
            since: Date(timeIntervalSince1970: milliseconds / 1000),
            processID: pid
        )
    }

    private var activity: Session.Activity {
        switch status {
        case "busy": .working
        case "waiting": .waiting
        case "idle": .idle
        default: .unknown
        }
    }

    /// A process id is reused after a crash or a restart. The start time tells the old owner from the new one.
    func belongs(toProcessStartedAt actual: Date) -> Bool {
        guard let procStart, let recorded = Self.parseStart(procStart) else { return true }
        return abs(recorded.timeIntervalSince(actual)) < 2
    }

    /// "Sun Dec 27 15:04:15 2026" in UTC. `ps` pads a one-digit day with a second space.
    private static func parseStart(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "EEE MMM d HH:mm:ss yyyy"
        return formatter.date(from: text.split(separator: " ").joined(separator: " "))
    }
}
