import AgentsFeature
import AntigravityAdapter
import ClaudeAdapter
import CodexAdapter
import Core
import HubKit
import Observation
import SessionOpening

extension HubModule {
    /// The agents' module: Claude Code, which it also answers, the sessions of Codex and Antigravity, and Claude on the user's servers. `isAnsweringOff` when the engine could not start.
    static func agents(answeredBy engine: RequestEngine, isAnsweringOff: Bool, _ preferences: Preferences, _ servers: Servers?, _ running: RunningSessions, _ limits: KnownLimits) -> HubModule {
        let changes = ModuleChanges()
        let opener = SessionOpener(.known)
        let sessions = AgentsStore(marks: preferences.turnMarks, hasWindow: { opener.hasWindow($0) }, limitEnds: { limits.end(for: $0) }) { changes.tell() }
        running.sessions = sessions
        let requests = RequestStore(broker: engine.broker) { changes.tell() }
        return .agents(
            sessions: sessions, requests: requests, changes: changes, isAnsweringOff: isAnsweringOff,
            open: { opener.open($0, among: sessions.all) },
            run: {
                engine.gate.set(.drawn, true)
                defer { engine.gate.set(.drawn, false) }
                async let reading: Void = sessions.follow(engine.watching(ClaudeSessionSource()))
                // Past the broker: what a change in these lists says of a request has only been tried with Claude.
                async let codex: Void = sessions.follow(CodexSessionSource(asks: engine.asks, stopped: engine.stops.tell))
                async let antigravity: Void = sessions.follow(AntigravitySessionSource(stopped: engine.stops.tell))
                async let elsewhere: Void? = servers?.follow(answeredBy: engine, sessions)
                async let stopping: Void = sessions.follow(engine.stops.stream())
                async let asking: Void = sessions.follow(engine.questions.stream())
                async let answering: Void = requests.follow()
                async let choosing: Void = sessions.follow(preferences)
                async let planning: Void = requests.follow(preferences)
                _ = await (reading, codex, antigravity, elsewhere, stopping, asking, answering, choosing, planning)
            }
        )
    }
}

extension [any TerminalTabs] {
    /// Those in which a click chooses the tab of the session. Another one is one more entry.
    static var known: Self { [ScriptedTabs.iTerm, ScriptedTabs.terminal, ScriptedTabs.ghostty] }
}

private extension AgentsStore {
    func follow(_ preferences: Preferences) async {
        for await (background, idle) in Observations({ (preferences.showsBackground, preferences.showsIdle) }) { (showsBackground, showsIdle) = (background, idle) }
    }
}

extension RequestStore {
    /// As the user has it in the settings, for as long as it runs.
    func follow(_ preferences: Preferences) async {
        for await choice in Observations({ preferences.afterPlan }) { afterPlan = choice.rule }
    }
}
