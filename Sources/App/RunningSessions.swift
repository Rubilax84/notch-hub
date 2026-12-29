import AgentsFeature
import Observation

/// The sessions as the module has them now, for the settings and for whoever keeps the Mac awake. The module is made anew each time it is turned on.
@MainActor @Observable
final class RunningSessions {
    weak var sessions: AgentsStore?

    /// Whether the agent has a session on this Mac now. `nil` where nobody can tell.
    func isRunning(_ agent: String) -> Bool? { sessions?.hasSession(of: agent) }

    /// Whether any agent works now, here or on a server.
    var isAtWork: Bool { sessions?.isAtWork ?? false }
}
