/// Puts on a server what the hub needs there, or takes it away. Only where the user has said so.
public protocol RemoteInstaller: Sendable {
    /// `nil` when all is there. After a failure the server is as it was before, unless the connection broke meanwhile, or it works all the same (`isPartial`).
    func setUp(_ host: RemoteHost) async -> SetUpFailure?
    /// `nil` when nothing of ours is left.
    func remove(_ host: RemoteHost) async -> SetUpFailure?
}

/// What went wrong, as far as the user can do something about it. None of it is in the words of the server.
public enum SetUpFailure: Equatable, Sendable {
    case unreachable(Obstacle?)
    /// The connection was lost, or another could not be made, when things were being put there.
    case broken
    case unknownSystem, unknownMachine
    /// No agent is there, or not where anybody would find it.
    case noAgent
    /// The folder of ours belongs to somebody else, or cannot be made.
    case folder
    /// The helper did not arrive whole, or does not run.
    case helper
    /// These agents did not take the plugin in, or did not give it up. By their names.
    case plugin([String])
    /// All is there but the plugin of these agents: they are as they were before, and the others work.
    case without([String])
    case tooLong
    /// Something else was said than was asked.
    case unclear

    /// What was wanted is there in part, and works.
    public var isPartial: Bool { if case .without = self { true } else { false } }

    /// After setting up: it ended before anything of ours could be put there.
    public var isBeforeAnything: Bool {
        switch self {
        case .unreachable, .unknownSystem, .unknownMachine, .noAgent: true
        case .broken, .folder, .helper, .plugin, .without, .tooLong, .unclear: false
        }
    }
}
