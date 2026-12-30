import Core
import Foundation
import VisibleText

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
    /// The Claude app's own id of the session; absent in a terminal.
    let hostSessionId: String?
    /// What started this Claude. One that was started by another has the word of that one.
    let entrypoint: String?

    /// `isPrinting`: it was started to print one answer and end (`claude -p`). `temporaryFolders` are those of the computer of `source`,
    /// and `lag` by how many seconds this Mac is ahead of it.
    func session(of source: AgentSource, isPrinting: Bool, temporaryFolders: [String], lag: Double = 0, profile: String? = nil) -> Session {
        let folder = URL(filePath: cwd, directoryHint: .isDirectory)
        let title = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return Session(
            id: SessionID(source: source, value: sessionId),
            name: (title.isEmpty ? folder.lastPathComponent : title).visibleInLine, // it stands on the card of a request too
            folder: folder,
            activity: activity,
            // A time beyond all reason would end the app when it is put into words.
            since: Date(timeIntervalSince1970: min(max(changedAt / 1000 + lag, 0), 1e11)),
            processID: pid,
            link: link,
            isBackground: isPrinting || entrypoint?.hasPrefix("sdk") == true || temporaryFolders.contains(where: isIn),
            profile: profile
        )
    }

    /// When it entered its present activity, as nearly as the file tells, in milliseconds since 1970.
    var changedAt: Double { statusUpdatedAt ?? updatedAt ?? startedAt ?? 0 }

    /// Nobody works in the folder for what programs throw away. A plugin that has Claude sum up a session does it there.
    private func isIn(_ temporaryFolder: String) -> Bool {
        func plain(_ path: String) -> String { path.hasPrefix("/private/") ? String(path.dropFirst("/private".count)) : path }
        return plain(cwd).hasPrefix(plain(temporaryFolder))
    }

    /// The link the Claude app itself gives out for use outside it. Not in its public documentation: seen in version 20.3155.
    private var link: URL? {
        guard let hostSessionId, hostSessionId.wholeMatch(of: /local_[A-Za-z0-9-]{1,64}/) != nil else { return nil }
        return URL(string: "claude://claude.ai/epitaxy/\(hostSessionId)")
    }

    private var activity: Session.Activity {
        switch status {
        case "busy": .working
        case "waiting": .waiting
        case "shell": .background // seen in 2.1.354 while a command went on after the answer
        case "idle": .idle
        default: .unknown
        }
    }

    /// A process id is reused after a crash or a restart. The start time tells the old owner from the new one.
    func belongs(toProcessStartedAt actual: Date) -> Bool {
        guard let procStart, let recorded = Self.parseStart(procStart) else { return true }
        return abs(recorded.timeIntervalSince(actual)) < 2
    }

    /// The same for a process of another computer. Linux counts in ticks since it was started, and so does Claude there;
    /// a Mac tells the seconds since 1970, and Claude there writes the date.
    func belongs(toProcessThereStartedAt actual: UInt64) -> Bool {
        guard let ticks = procStart.flatMap(UInt64.init) else { return belongs(toProcessStartedAt: Date(timeIntervalSince1970: Double(actual))) }
        return ticks == actual
    }

    /// "Sun Dec 27 15:04:15 2026" in UTC. `ps` pads a one-digit day with a second space.
    private static func parseStart(_ text: String) -> Date? {
        startFormatter.date(from: text.split(separator: " ").joined(separator: " "))
    }

    /// Kept, since making one costs more than the rest of a scan.
    private static let startFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "EEE MMM d HH:mm:ss yyyy"
        return formatter
    }()
}
