/// Puts on a server what the hub needs there, or takes it away. Only where the user has said so.
public protocol RemoteInstaller: Sendable {
    /// `nil` when all is there. After a failure the server is as it was before, unless the connection broke meanwhile.
    func setUp(_ host: RemoteHost) async -> SetUpFailure?
    /// `nil` when nothing of ours is left.
    func remove(_ host: RemoteHost) async -> SetUpFailure?
}

/// What went wrong, as far as the user can do something about it. None of it is in the words of the server.
public enum SetUpFailure: Equatable, Sendable {
    case unreachable(Obstacle?)
    case unknownSystem, unknownMachine
    /// The agent is not there, or not where anybody would find it.
    case noAgent
    /// The folder of ours belongs to somebody else, or cannot be made.
    case folder
    /// The helper did not arrive whole, or does not run.
    case helper
    /// The agent did not take the plugin in, or did not give it up.
    case plugin
    case tooLong
    /// Something else was said than was asked.
    case unclear
}
