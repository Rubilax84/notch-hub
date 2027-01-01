import Foundation

/// The file in which Codex 0.180 writes down a session, one JSON object to a line. The format is undocumented. The conversation is in it too:
/// of each line only the beginning is looked at, which tells its kind, and nothing of the rest is kept.
struct Rollout {
    /// The first line.
    struct Head: Equatable {
        let id: String
        let folder: String
        /// The user talks to it, in a terminal or an editor. Others were started by a program or by another session.
        let isForTheUser: Bool

        /// `source` is the word that tells who has started it, where there is one.
        init(id: String, folder: String, source: String?) {
            self.id = id
            self.folder = folder
            isForTheUser = ["cli", "vscode"].contains(source)
        }
    }

    private static let headLimit = 1_048_576
    private static let chunk = 262_144
    /// The time and the kind of a line stand well within this.
    private static let beginning = 256

    private(set) var head: Head?
    /// The first line is still being written.
    private(set) var isJustBegun = false
    private(set) var isWorking = false
    /// Since when it works or rests.
    private(set) var since = Date.distantPast

    /// When something that the agent had asked to be done was last over, or refused.
    var lastResult: Date? { Self.time(resultTime) }

    private let file: URL
    /// As it was written: most are never asked for.
    private var resultTime: String?
    private var offset: UInt64 = 0
    /// The beginning of the line that is not finished yet.
    private var line: [UInt8] = []

    init(_ file: URL) { self.file = file }

    /// Takes in what has been written since the last time.
    mutating func readOn() {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return }
        defer { try? handle.close() }
        if head == nil { readHead(handle) }
        guard let end = try? handle.seekToEnd() else { return }
        if end < offset { (offset, line, isWorking, resultTime) = (0, [], false, nil) } // written anew
        guard end > offset, (try? handle.seek(toOffset: offset)) != nil else { return }
        // Each piece is given back before the next: a long session has hundreds of megabytes.
        while autoreleasepool(invoking: { takeNext(handle) }) {}
    }

    /// `false` at the end of the file.
    private mutating func takeNext(_ handle: FileHandle) -> Bool {
        guard let data = try? handle.read(upToCount: Self.chunk), !data.isEmpty else { return false }
        offset += UInt64(data.count)
        take(data)
        return true
    }

    private mutating func readHead(_ handle: FileHandle) {
        guard (try? handle.seek(toOffset: 0)) != nil else { return }
        let data = (try? handle.read(upToCount: Self.headLimit)) ?? Data() // nothing at all in an empty file
        let end = data.firstIndex(of: 0x0A)
        isJustBegun = end == nil && data.count < Self.headLimit
        guard let end, let first = try? JSONDecoder().decode(FirstLine.self, from: data[..<end]), first.type == "session_meta" else { return }
        head = Head(id: first.payload.id, folder: first.payload.cwd, source: first.payload.source?.word)
        since = Self.time(first.timestamp) ?? since
    }

    private mutating func take(_ data: Data) {
        data.withUnsafeBytes { bytes in
            var rest = bytes[...]
            while let end = rest.firstNewline {
                line += rest[..<end].prefix(Self.beginning - line.count)
                finishLine()
                rest = rest[(end + 1)...]
            }
            line += rest.prefix(Self.beginning - line.count)
        }
    }

    /// Within a text every quotation mark has a backslash before it, so nothing that was said can look like this.
    private mutating func finishLine() {
        defer { line.removeAll(keepingCapacity: true) }
        let words = String(decoding: line, as: UTF8.self)
        guard let mark = words.range(of: #"","payload":{"type":""#) else { return } // looked for once: a long session has very many lines
        let type = words[..<mark.lowerBound], kind = words[mark.upperBound...].prefix { $0 != "\"" }
        if type.hasSuffix(#""type":"response_item"#), kind.hasSuffix("_output") { resultTime = words.timeWritten ?? resultTime }
        guard type.hasSuffix(#""type":"event_msg"#) else { return }
        switch kind {
        case "task_started", "turn_started": isWorking = true
        case "task_complete", "turn_complete", "turn_aborted": isWorking = false
        default: return
        }
        since = Self.time(words.timeWritten) ?? since
    }

    /// As it writes the time of each line.
    static func time(_ text: String?) -> Date? {
        text.flatMap { try? Date($0, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) }
    }
}

private extension Slice<UnsafeRawBufferPointer> {
    /// `firstIndex(of:)` looks at one byte after the other, and a session has millions of them.
    var firstNewline: Int? {
        let bytes = UnsafeRawBufferPointer(rebasing: self)
        guard let start = bytes.baseAddress, let found = memchr(start, 0x0A, bytes.count) else { return nil }
        return startIndex + (UnsafeRawPointer(found) - start)
    }
}

private extension String {
    /// Of a line.
    var timeWritten: String? { word(after: #"{"timestamp":""#) }

    /// What stands between this and the next quotation mark.
    func word(after mark: String) -> String? {
        guard let start = range(of: mark)?.upperBound, let end = self[start...].firstIndex(of: "\"") else { return nil }
        return String(self[start..<end])
    }
}

private struct FirstLine: Decodable {
    struct Payload: Decodable {
        let id: String
        let cwd: String
        let source: Source?
    }

    /// A word, or for a session that another one has started an object.
    struct Source: Decodable {
        let word: String?
        init(from decoder: any Decoder) throws { word = try? decoder.singleValueContainer().decode(String.self) }
    }

    let timestamp: String?
    let type: String
    let payload: Payload
}
