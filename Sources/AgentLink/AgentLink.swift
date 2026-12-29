/// A login of an agent, and whether that agent brings its requests to the notch.
public struct AgentLogin: Equatable, Sendable, Identifiable {
    /// The same for as long as the login is there.
    public let id: String
    /// `nil` for the usual one.
    public let name: String?
    public let isLinked: Bool
    /// It has the plugin of an earlier hub. Then it does not count as linked.
    public let isOutdated: Bool
    /// Somebody works with it. One that only lies there is not offered to be linked.
    public let isInUse: Bool

    public init(id: String, name: String?, isLinked: Bool, isOutdated: Bool = false, isInUse: Bool = true) {
        self.id = id
        self.name = name
        self.isLinked = isLinked
        self.isOutdated = isOutdated && !isLinked
        self.isInUse = isInUse
    }
}

/// Why nothing is known of any login of an agent.
public enum AgentAbsence: Sendable {
    /// Its program was not found on this Mac.
    case missing
    /// It is there, and nobody has worked with it yet.
    case unused
    /// It is there and did not tell.
    case silent
    /// This hub came without what is put into it.
    case unsupported
}

/// Changes an agent's own settings, and so does it only where the user has said so.
public protocol AgentLinker: Sendable {
    /// The usual login first. Only looks. A login that does not answer is left out: nothing is known of it.
    func logins() async -> [AgentLogin]
    /// Asked where `logins` told of none. Only looks for files.
    func absence() -> AgentAbsence
    /// Whether it is so afterwards, as the agent tells it.
    func link(_ id: AgentLogin.ID) async -> Bool
    func unlink(_ id: AgentLogin.ID) async -> Bool
}
