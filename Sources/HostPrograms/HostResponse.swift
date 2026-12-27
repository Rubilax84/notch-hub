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

    /// When the host is to be asked again, if it asks to wait. GitHub writes the names with an `x-`, GitLab without.
    func opens(now: Date) -> Date? {
        if let wait = headers["retry-after"].flatMap(TimeInterval.init) { return now + wait }
        guard number("ratelimit-remaining") == 0 else { return nil }
        return number("ratelimit-reset").map(Date.init(timeIntervalSince1970:))
    }

    private func number(_ name: String) -> TimeInterval? { (headers[name] ?? headers["x-" + name]).flatMap(TimeInterval.init) }
}
