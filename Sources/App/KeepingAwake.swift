import KeepAwake
import MacPower
import Observation

extension AwakeKeeper {
    /// Keeps this Mac awake as the settings have it, and by what the agents do.
    convenience init(_ preferences: Preferences, _ running: RunningSessions) {
        self.init(
            preferences.keepAwake, save: { preferences.keepAwake = $0 },
            power: MacPowerSource(), work: AgentWork(running: running) { !preferences.pluginsOff.contains("agents") }, blocker: MacSleepBlocker()
        )
    }
}

/// The work of the agents, for those who must not know what an agent is.
struct AgentWork: WorkSource {
    let running: RunningSessions
    /// Whether the plugin that knows the sessions is on. One that is off tells nothing, and what it knew last says nothing of now.
    let isKnown: @MainActor () -> Bool

    let words = WorkWords(
        choice: "While Agents Work", presence: "an agent is at work", absence: "No agent is at work", silence: "Needs Sessions, which is off in Settings"
    )

    func follow(_ tell: @escaping @MainActor (Bool?) -> Void) async {
        for await isAtWork in Observations({ isKnown() ? running.isAtWork : nil }) { tell(isAtWork) }
    }
}
