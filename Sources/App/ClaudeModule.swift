import AgentsFeature
import AppKit
import ClaudeAdapter
import Core
import HubKit

extension HubModule {
    /// The agents' module, fed by Claude Code. `isAnsweringOff` when the engine could not start.
    static func claude(answeredBy engine: RequestEngine, isAnsweringOff: Bool) -> HubModule {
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
                async let reading: Void = sessions.follow(engine.watching(ClaudeSessionSource()))
                async let answering: Void = requests.follow()
                _ = await (reading, answering)
            }
        )
    }
}
