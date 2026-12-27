import Core
import HubKit
import NotchShell

extension HubModule {
    /// Coding agents: their sessions, and the requests they wait with.
    ///
    /// `run` feeds both stores. `open` tells whether it could show the session.
    public static func agents(
        sessions: AgentsStore, requests: RequestStore, changes: ModuleChanges, isAnsweringOff: Bool,
        open: @escaping (Session) -> Bool, run: @escaping () async -> Void
    ) -> HubModule {
        let show = { (session: Session, dismiss: () -> Void) in
            let isOpen = open(session)
            if isOpen { dismiss() }
            return isOpen
        }
        return HubModule(
            id: ID("agents"), name: "Sessions", changes: changes, run: run,
            glance: { Glance(sessions.rows.map(\.status)) },
            section: ModuleSection(isEmpty: { sessions.rows.isEmpty && sessions.failures.isEmpty }, seen: { sessions.markSeen() }) { dismiss in
                SessionListView(store: sessions, isAnsweringOff: isAnsweringOff) { _ = show($0, dismiss) }
            },
            attention: ModuleAttention(current: { Attention(requests) }) { dismiss in
                RequestCardView(store: requests, sessions: sessions) { show($0, dismiss) }
            }
        )
    }
}
