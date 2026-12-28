import AgentsFeature
import AntigravityAdapter
import AppKit
import ClaudeAdapter
import CodexAdapter
import Core
import HubKit
import Observation

extension HubModule {
    /// The agents' module: Claude Code, which it also answers, and the sessions of Codex and Antigravity. `isAnsweringOff` when the engine could not start.
    static func agents(answeredBy engine: RequestEngine, isAnsweringOff: Bool, _ preferences: Preferences) -> HubModule {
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
                // Past the broker: it takes each list it is given for all sessions there are, and would end Claude's requests.
                async let codex: Void = sessions.follow(CodexSessionSource())
                async let antigravity: Void = sessions.follow(AntigravitySessionSource())
                async let answering: Void = requests.follow()
                async let choosing: Void = sessions.follow(preferences)
                _ = await (reading, codex, antigravity, answering, choosing)
            }
        )
    }
}

private extension AgentsStore {
    func follow(_ preferences: Preferences) async {
        for await (background, idle) in Observations({ (preferences.showsBackground, preferences.showsIdle) }) { (showsBackground, showsIdle) = (background, idle) }
    }
}
