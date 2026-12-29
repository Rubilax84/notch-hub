import Core

/// How a source is called, here and on another computer.
extension AgentSource {
    /// Longer than this a computer's name would push away what stands beside it. Its beginning and its end say the most.
    static let longestComputer = 24

    private var shortComputer: String? {
        computer.map { name in
            guard name.count > Self.longestComputer else { return name }
            let half = Self.longestComputer / 2
            return "\(name.prefix(half))…\(name.suffix(half - 1))"
        }
    }

    /// The agent, and where it is if that is not here.
    var called: String { shortComputer.map { "\(name) on \($0)" } ?? name }

    /// What tells it from the sources beside it, where all of them may be of one agent. `nil` where nothing has to be told.
    func distinction(amongSeveral isMixed: Bool) -> String? { isMixed ? called : shortComputer }

    /// No two sources have the same, however much their names are alike.
    var key: String { [name, computer].compactMap(\.self).joined(separator: "@") }
}
