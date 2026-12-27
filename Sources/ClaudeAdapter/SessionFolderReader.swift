import Core
import Foundation

/// Reads the live sessions of one `sessions` folder.
struct SessionFolderReader: Sendable {
    let folder: URL
    let processes: any ProcessInspecting
    private static let sizeLimit = 1_048_576

    /// `previous` fills in for a file caught halfway through being written.
    func read(previous: [URL: Session]) -> [URL: Session] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        var result: [URL: Session] = [:]
        for file in files where Self.isSessionFile(file) {
            if let decoded = decode(file) {
                if let start = processes.startTime(of: decoded.pid), decoded.belongs(toProcessStartedAt: start) {
                    result[file] = decoded.session
                }
            } else if let last = previous[file], processes.startTime(of: last.processID) != nil {
                result[file] = last
            }
        }
        return result
    }

    /// Keys and other files stand beside the sessions and are never opened.
    private static func isSessionFile(_ file: URL) -> Bool {
        file.pathExtension == "json" && Int32(file.deletingPathExtension().lastPathComponent) != nil
    }

    private func decode(_ file: URL) -> SessionFile? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: Self.sizeLimit) else { return nil }
        return try? JSONDecoder().decode(SessionFile.self, from: data)
    }
}
