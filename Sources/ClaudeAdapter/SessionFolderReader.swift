import Core
import Foundation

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
    let processes: any ProcessInspecting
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
            guard let owner = Self.owner(of: file) else { continue }
            if let decoded = decode(file) {
                if let start = processes.startTime(of: decoded.pid), decoded.belongs(toProcessStartedAt: start) {
                    reading.sessions[file] = decoded.session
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

    /// A file older than the process was left by an earlier owner of the same id.
    private func isOfRunningProcess(_ file: URL, _ owner: Int32) -> Bool {
        guard let start = processes.startTime(of: owner),
              let written = try? FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))[.modificationDate] as? Date
        else { return false }
        return written > start.addingTimeInterval(-2)
    }

    private func decode(_ file: URL) -> SessionFile? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: Self.sizeLimit) else { return nil }
        return try? JSONDecoder().decode(SessionFile.self, from: data)
    }
}
