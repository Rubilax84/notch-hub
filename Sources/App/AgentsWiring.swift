import AgentsFeature
import AntigravityAdapter
import AppKit
import ClaudeAdapter
import CodexAdapter
import Core
import HubKit
import Observation

extension HubModule {
    /// The agents' module: Claude Code, which it also answers, the sessions of Codex and Antigravity, and Claude on the user's servers. `isAnsweringOff` when the engine could not start.
    static func agents(answeredBy engine: RequestEngine, isAnsweringOff: Bool, _ preferences: Preferences, _ servers: Servers?) -> HubModule {
        let changes = ModuleChanges()
        let sessions = AgentsStore { changes.tell() }
        let requests = RequestStore(broker: engine.broker) { changes.tell() }
        let opener = SessionOpener()
        return .agents(
            sessions: sessions, requests: requests, changes: changes, isAnsweringOff: isAnsweringOff,
            open: { session in
                let isOpen = opener.open(session)
                if !isOpen { NSSound.beep() }
                return isOpen
            },
            run: {
                engine.gate.set(.drawn, true)
                defer { engine.gate.set(.drawn, false) }
                async let reading: Void = sessions.follow(engine.watching(ClaudeSessionSource()))
                // Past the broker: what a change in these lists says of a request has only been tried with Claude.
                async let codex: Void = sessions.follow(CodexSessionSource())
                async let antigravity: Void = sessions.follow(AntigravitySessionSource())
                async let elsewhere: Void? = servers?.follow(answeredBy: engine, sessions)
                async let answering: Void = requests.follow()
                async let choosing: Void = sessions.follow(preferences)
                _ = await (reading, codex, antigravity, elsewhere, answering, choosing)
            }
        )
    }
}

private extension AgentsStore {
    func follow(_ preferences: Preferences) async {
        for await (background, idle) in Observations({ (preferences.showsBackground, preferences.showsIdle) }) { (showsBackground, showsIdle) = (background, idle) }
    }
}
