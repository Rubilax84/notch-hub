import Foundation

/// What the lines of a rollout tell of its turns, each by its beginning alone.
struct RolloutTurns {
    private enum Mark {
        static let payload = Array(#"","payload":{"type":""#.utf8), item = Array(#""type":"response_item"#.utf8), event = Array(#""type":"event_msg"#.utf8)
        static let output = Array("_output".utf8), time = Array(#"{"timestamp":""#.utf8)
    }

    private(set) var isWorking = false
    /// Since when it works or rests.
    private(set) var since = Date.distantPast
    /// Where the line stands that says that the last turn is over. `nil` while one goes on, and for one that the user has broken off.
    private(set) var end: Range<UInt64>?
    /// As it was written: most are never asked for.
    private var resultTime: String?

    /// When something that the agent had asked to be done was last over, or refused.
    var lastResult: Date? { Self.time(resultTime) }

    /// The session begins: it rests until its first turn.
    mutating func begin(_ time: String?) { since = Self.time(time) ?? since }

    /// The file has been written anew, and is read from its first line.
    mutating func startOver() { (isWorking, end, resultTime) = (false, nil, nil) }

    mutating func take(_ line: [UInt8], at place: Range<UInt64>) {
        guard let mark = line[...].place(of: Mark.payload) else { return }
        let type = line[..<mark.lowerBound], kind = line[mark.upperBound...].prefix { $0 != .quote }
        if type.ends(in: Mark.item), kind.ends(in: Mark.output) { resultTime = Self.timeWritten(in: line) ?? resultTime }
        guard type.ends(in: Mark.event) else { return }
        switch String(decoding: kind, as: UTF8.self) {
        case "task_started", "turn_started": (isWorking, end) = (true, nil)
        case "task_complete", "turn_complete": (isWorking, end) = (false, place)
        case "turn_aborted": (isWorking, end) = (false, nil)
        default: return
        }
        since = Self.time(Self.timeWritten(in: line)) ?? since
    }

    /// What stands between its mark and the next quotation mark.
    private static func timeWritten(in line: [UInt8]) -> String? {
        guard let start = line[...].place(of: Mark.time)?.upperBound, let end = line[start...].firstIndex(of: .quote) else { return nil }
        return String(decoding: line[start..<end], as: UTF8.self)
    }

    /// As Codex writes the time of each line.
    static func time(_ text: String?) -> Date? {
        text.flatMap { try? Date($0, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) }
    }
}
