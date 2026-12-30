import Core
import Foundation
import SystemWatch

/// What one look into a `sessions` folder gave.
struct FolderReading: Equatable, Sendable {
    var sessions: [URL: Session] = [:]
    /// Processes that run and whose files cannot be understood.
    var unreadable: Set<Int32> = []
    /// The folder is there, or may be, and the system does not let us in.
    var isClosed = false

    var isFailing: Bool { isClosed || (sessions.isEmpty && !unreadable.isEmpty) }
}

/// Reads the live sessions of one `sessions` folder.
struct SessionFolderReader: Sendable {
    let folder: URL
    /// The login whose folder it is, `nil` for the usual one.
    var profile: String?
    let processes: any ProcessInspecting
    /// This app. A Claude that it has started itself, or through another program, is asked something and is nobody's session.
    var hub = ProcessInfo.processInfo.processIdentifier
    private static let printing: Set = ["-p", "--print"]
    private static let sizeLimit = 1_048_576

    /// `previous` fills in for a file caught halfway through being written.
    func read(previous: [URL: Session]) -> FolderReading {
        let path = folder.path(percentEncoded: false)
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else {
            // Foundation says "no such file" of a closed folder too.
            let isAbsent = access(path, F_OK) != 0 && (errno == ENOENT || errno == ENOTDIR)
            return FolderReading(isClosed: !isAbsent)
        }
        var reading = FolderReading()
        for file in files {
            guard let owner = Self.owner(of: file), !isStartedByHub(owner) else { continue }
            if let decoded = decode(file) {
                if let start = processes.startTime(of: decoded.pid), decoded.belongs(toProcessStartedAt: start) {
                    reading.sessions[file] = decoded.session(
                        of: .claude, isPrinting: processes.wasStarted(decoded.pid, withAnyOf: Self.printing),
                        temporaryFolders: [FileManager.default.temporaryDirectory.path(percentEncoded: false)], profile: profile
                    )
                }
            } else if let last = previous[file] {
                if processes.startTime(of: last.processID) != nil { reading.sessions[file] = last }
            } else if isOfRunningProcess(file, owner) {
                reading.unreadable.insert(owner)
            }
        }
        return reading
    }

    /// The process a session file is named after. Keys and other files stand beside them and are never opened.
    private static func owner(of file: URL) -> Int32? {
        file.pathExtension == "json" ? Int32(file.deletingPathExtension().lastPathComponent) : nil
    }

    /// Four or five looks at the system's list of processes, about 0.04 ms for a session: too little to be worth remembering.
    private func isStartedByHub(_ process: Int32) -> Bool { processes.lineage(of: process).dropFirst().contains(hub) }

    /// A file older than the process was left by an earlier owner of the same id.
    private func isOfRunningProcess(_ file: URL, _ owner: Int32) -> Bool {
        guard let start = processes.startTime(of: owner),
              let written = try? FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))[.modificationDate] as? Date
        else { return false }
        return written > start.addingTimeInterval(-2)
    }

    private func decode(_ file: URL) -> SessionFile? {
        // A pipe of that name would hold the list for ever.
        guard file.isOwnFile, let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: Self.sizeLimit) else { return nil }
        return try? JSONDecoder().decode(SessionFile.self, from: data)
    }
}
