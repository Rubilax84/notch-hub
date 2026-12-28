import Foundation

/// An answer as `--include` prints it: the first line, the headers, an empty line and the body.
struct HostResponse {
    let status: Int
    let body: Data
    private let headers: [String: String]

    /// `nil` for anything else, such as nothing at all.
    init?(_ printed: Data) {
        guard let end = printed.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        var lines = String(decoding: printed[..<end.lowerBound], as: UTF8.self).split(whereSeparator: \.isNewline)
        guard let first = lines.first?.split(separator: " "), first.count > 1, first[0].hasPrefix("HTTP/"), let status = Int(first[1]) else { return nil }
        lines.removeFirst()
        self.status = status
        body = Data(printed[end.upperBound...])
        headers = Dictionary(lines.compactMap { line in
            let parts = line.split(separator: ":", maxSplits: 1)
            return parts.count == 2 ? (parts[0].lowercased(), parts[1].trimmingCharacters(in: .whitespaces)) : nil
        }) { first, _ in first }
    }

    /// Nobody is waited for longer than this. A number without end, which a host can write too, would end the app.
    private static let longestWait: TimeInterval = 24 * 60 * 60

    /// When the host is to be asked again, if it asks to wait. GitHub writes the names with an `x-`, GitLab without.
    func opens(now: Date) -> Date? {
        if let wait = number("retry-after") { return now + min(wait, Self.longestWait) }
        guard number("ratelimit-remaining") == 0 else { return nil }
        return number("ratelimit-reset").map { min(Date(timeIntervalSince1970: $0), now + Self.longestWait) }
    }

    private func number(_ name: String) -> TimeInterval? { (headers[name] ?? headers["x-" + name]).flatMap(TimeInterval.init).flatMap { $0.isNaN ? nil : $0 } }
}
