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
struct SessionFolderReader {
    private static let sizeLimit = 1_048_576

    let folder: URL
    /// The login whose folder it is, `nil` for the usual one.
    let profile: String?
    private let processes: any ProcessInspecting
    private var origins: SessionOrigins

    /// `hub` is this app. A Claude that it has started itself, or through another program, is asked something and is nobody's session.
    init(folder: URL, profile: String? = nil, processes: any ProcessInspecting, hub: Int32 = ProcessInfo.processInfo.processIdentifier) {
        self.folder = folder
        self.profile = profile
        self.processes = processes
        origins = SessionOrigins(processes: processes, hub: hub)
    }

    /// `previous` fills in for a file caught halfway through being written.
    mutating func read(previous: [URL: Session]) -> FolderReading {
        let path = folder.path(percentEncoded: false)
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else {
            // Foundation says "no such file" of a closed folder too.
            let isAbsent = access(path, F_OK) != 0 && (errno == ENOENT || errno == ENOTDIR)
            return FolderReading(isClosed: !isAbsent)
        }
        var reading = FolderReading(), owners: Set<Int32> = []
        for file in files {
            guard let owner = Self.owner(of: file) else { continue }
            owners.insert(owner)
            if origins.origin(of: owner)?.isFromHub == true { continue }
            if let decoded = decode(file) {
                if let origin = origins.origin(of: decoded.pid), decoded.belongs(toProcessStartedAt: origin.start) {
                    reading.sessions[file] = decoded.session(
                        of: .claude, isPrinting: origin.isPrinting,
                        temporaryFolders: [FileManager.default.temporaryDirectory.path(percentEncoded: false)], profile: profile
                    )
                }
            } else if let last = previous[file] {
                if processes.startTime(of: last.processID) != nil { reading.sessions[file] = last }
            } else if isOfRunningProcess(file, owner) {
                reading.unreadable.insert(owner)
            }
        }
        origins.keep(only: owners)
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
        // A pipe of that name would hold the list for ever.
        guard file.isOwnFile, let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: Self.sizeLimit) else { return nil }
        return try? JSONDecoder().decode(SessionFile.self, from: data)
    }
}
