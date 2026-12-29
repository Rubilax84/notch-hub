import RemoteHosts

extension Obstacle {
    /// From what `ssh` complained of before it gave up; `nil` when that says nothing we know. A server may have had its say in it too,
    /// so nothing but one of our own words comes out of it.
    init?(complaint: String) {
        let lines = complaint.split(whereSeparator: \.isNewline)
        // The last word is that of `ssh` itself.
        for line in lines.reversed() {
            if line.hasPrefix("Host key verification failed") {
                self = lines.contains { $0.hasPrefix("Host key for ") && $0.contains(" has changed") } ? .changedKey : .unknownKey
            } else if line.contains("Could not resolve hostname") {
                self = .unknownName
            } else if line.contains("Permission denied (") || line.contains("Too many authentication failures") {
                self = .refused
            } else if line.hasPrefix("ssh: connect to host "), line.hasSuffix("No route to host") {
                self = .noWay
            } else if line.hasPrefix("ssh: connect to host "), line.hasSuffix("Connection refused") {
                self = .closed
            } else if line.hasPrefix("ssh: connect to host "), line.hasSuffix("Network is unreachable") {
                self = .noNetwork
            } else if line.hasPrefix("ssh: connect to host ") || line.hasPrefix("Connection timed out") {
                self = .noAnswer
            } else {
                continue
            }
            return
        }
        return nil
    }
}
