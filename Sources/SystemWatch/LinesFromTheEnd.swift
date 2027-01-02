import Foundation

/// The record an agent keeps of a session, one JSON object to a line, looked through from its end: what counts is what was written last.
public struct LinesFromTheEnd {
    /// How far back is looked. Much may have been read since.
    private static let farthest = 16 * 1_048_576, piece = 1_048_576
    private static let end = UInt8(ascii: "\n")

    private let file: URL

    /// `nil` for what is no such record of this user. The path comes from a hook, which anybody may have called.
    public init?(of path: String?) {
        guard let path, path.hasPrefix("/"), path.hasSuffix(".jsonl"), case let file = URL(filePath: path), file.isOwnFile else { return nil }
        self.file = file
    }

    /// What `read` makes of the last line with this mark that it makes anything of. The others are only looked through for the mark.
    public func last<Found>(with mark: Data, _ read: (Data) -> Found?) -> Found? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        guard var place = try? handle.seekToEnd() else { return nil }
        let first = place > Self.farthest ? place - UInt64(Self.farthest) : 0
        var rest = Data() // of the line whose beginning is still to come
        while place > first {
            let size = min(UInt64(Self.piece), place - first)
            place -= size
            guard (try? handle.seek(toOffset: place)) != nil, let part = try? handle.read(upToCount: Int(size)), part.count == Int(size) else { return nil }
            var lines = (part + rest).split(separator: Self.end, omittingEmptySubsequences: false)
            rest = place > 0 ? Data(lines.removeFirst()) : Data()
            for line in lines.reversed() where line.range(of: mark) != nil {
                if let found = read(Data(line)) { return found }
            }
        }
        return nil
    }
}
