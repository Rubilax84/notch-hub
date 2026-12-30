import Core
import Foundation
import HookRequests
import SystemWatch

/// How Claude worked before it planned, by its own record of the session. Its hook is told only that it plans.
///
/// The record is undocumented (seen in 2.1.358): each word of the user, and a line of its own, has the mode at its top. So this is only a hint, and never
/// decides anything: the user does. A session that began with a plan has no other mode in it.
struct ModeBeforePlan {
    /// How far back is looked. A plan may come after much was read.
    private static let farthest = 16 * 1_048_576, piece = 1_048_576
    private static let name = Data(#""permissionMode""#.utf8), end = UInt8(ascii: "\n")

    let mode: WorkMode?

    init(record path: String?) {
        guard let path, path.hasPrefix("/"), path.hasSuffix(".jsonl"), case let file = URL(filePath: path), file.isOwnFile,
              let handle = try? FileHandle(forReadingFrom: file) else { mode = nil; return }
        defer { try? handle.close() }
        mode = Self.last(in: handle).flatMap(Self.known)
    }

    /// The last mode that is no planning, from the end on.
    private static func last(in file: FileHandle) -> String? {
        guard var place = try? file.seekToEnd() else { return nil }
        let first = place > farthest ? place - UInt64(farthest) : 0
        var rest = Data() // of the line whose beginning is still to come
        while place > first {
            let size = min(UInt64(piece), place - first)
            place -= size
            guard (try? file.seek(toOffset: place)) != nil, let read = try? file.read(upToCount: Int(size)), read.count == Int(size) else { return nil }
            var lines = (read + rest).split(separator: end, omittingEmptySubsequences: false)
            rest = place > 0 ? Data(lines.removeFirst()) : Data()
            for line in lines.reversed() where line.range(of: name) != nil {
                if let mode = mode(of: Data(line)), mode != "plan" { return mode }
            }
        }
        return nil
    }

    /// Only from the top of the line: in what a tool was given anything may stand. What a helper of the session does is not told of here.
    private static func mode(of line: Data) -> String? {
        guard let fields = JSONValue(parsing: line)?.object, fields["isSidechain"]?.bool != true else { return nil }
        return fields["permissionMode"]?.string
    }

    private static func known(_ word: String) -> WorkMode? {
        switch word {
        case "default": .manual
        case "auto": .auto
        default: nil
        }
    }
}
