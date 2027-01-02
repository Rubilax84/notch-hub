import Core
import Foundation

/// How a turn ended, by the line of its rollout that says so (Codex 0.180, undocumented). Where an error has ended it, the line has its kind near the end.
struct TurnEnding {
    /// Before its kind stand the last words of the agent and those of the error, as long as they may be: nobody needs them here. What follows are times.
    private static let length: UInt64 = 512
    private static let cause = Array(#""codex_error_info":"#.utf8), status = Array(#""http_status_code":"#.utf8)

    let file: URL
    /// Without the line break.
    let line: Range<UInt64>

    /// Why it was stopped, `nil` for a turn that came to its end.
    func stop() -> StopCause? {
        let end = lastBytes()[...]
        guard let mark = end.place(of: Self.cause) else { return nil }
        // A word, or an object of that name with the number in it that the service has answered with. Neither has a brace within a text.
        let told = end[mark.upperBound...].prefix { $0 != UInt8(ascii: "}") }
        let kind = told.split(separator: .quote, maxSplits: 2, omittingEmptySubsequences: false).dropFirst().first
        let number = told.place(of: Self.status).flatMap { Int(String(decoding: told[$0.upperBound...].prefix { (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) }, as: UTF8.self)) }
        return StopCause(kind: kind.map { String(decoding: $0, as: UTF8.self) }, answer: number)
    }

    /// Never of the line before: there an error may stand that has ended nothing.
    private func lastBytes() -> [UInt8] {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return [] }
        defer { try? handle.close() }
        let count = min(Self.length, line.upperBound - line.lowerBound)
        guard (try? handle.seek(toOffset: line.upperBound - count)) != nil, let bytes = try? handle.read(upToCount: Int(count)) else { return [] }
        return Array(bytes)
    }
}

private extension StopCause {
    init(kind: String?, answer number: Int?) {
        self = switch (kind, number) {
        case ("usage_limit_exceeded", _), ("rate_limit_exceeded", _), (_, 429): .tooManyRequests
        case ("unauthorized", _), (_, 401): .signIn
        case (_, 402): .billing
        default: .other
        }
    }
}
