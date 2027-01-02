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
            if isOpen {
                sessions.went(to: session)
                dismiss()
            } else { sessions.miss(session) }
            return isOpen
        }
        return HubModule(
            id: ID("agents"), name: "Sessions", changes: changes, run: run,
            glance: { Glance(rows: sessions.rows) }, happenings: { sessions.rows.compactMap(\.happening) },
            openNote: { id in sessions.rows.first { $0.noteID == id && $0.opens }.map { show($0.session) {} } ?? false },
            section: ModuleSection(
                tiles: {
                    // Answering that is off is worth a line, not a tile of its own.
                    let rows = sessions.rows, resting = sessions.resting
                    guard !rows.isEmpty || !resting.isEmpty || !sessions.failures.isEmpty else { return [] }
                    return SessionTiles(rows, resting: resting.count).tiles(notes: sessions.notes(isAnsweringOff: isAnsweringOff), clear: { sessions.clear($0) }) { _ = show($0, $1) }
                },
                seen: { sessions.markSeen() },
                closed: ClosedTiles(areThere: { sessions.hasClosed }, show: { sessions.showClosed() })
            ) { dismiss in
                SessionPage(store: sessions, isAnsweringOff: isAnsweringOff) { _ = show($0, dismiss) }
            },
            attention: ModuleAttention(current: { Attention(requests, of: sessions) }) { dismiss in
                RequestCardView(store: requests, sessions: sessions) { show($0, dismiss) }
            }
        )
    }
}
