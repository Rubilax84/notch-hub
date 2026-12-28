import Foundation

/// The titles of sessions, from `session_index.jsonl` beside the folder of the rollouts. Read again only when it has changed.
struct ThreadNames {
    private struct Entry: Decodable {
        let id: String
        let thread_name: String
    }

    private struct Index {
        let written: Date
        let names: [String: String]
    }

    private static let sizeLimit = 4_194_304
    private var indexes: [URL: Index] = [:]

    mutating func name(of id: String, besides rollout: URL) -> String? {
        guard let folder = rollout.pathComponents.lastIndex(of: "sessions") else { return nil }
        let above = rollout.pathComponents.count - folder
        let home = (0..<above).reduce(rollout) { url, _ in url.deletingLastPathComponent() }
        let file = home.appending(path: "session_index.jsonl", directoryHint: .notDirectory)
        guard file.isOwnFile, let written = try? FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))[.modificationDate] as? Date
        else { return nil }
        if indexes[file]?.written != written { indexes[file] = Index(written: written, names: Self.read(file)) }
        return indexes[file]?.names[id]?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func read(_ file: URL) -> [String: String] {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return [:] }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: sizeLimit) else { return [:] }
        let decoder = JSONDecoder()
        let entries = data.split(separator: 0x0A).compactMap { try? decoder.decode(Entry.self, from: $0) }
        return Dictionary(entries.map { ($0.id, $0.thread_name) }, uniquingKeysWith: { _, later in later })
    }
}
