import Core
import HubStyle
import SwiftUI

/// Every session, those that wait first, and what does not work.
struct SessionPage: View {
    static let tint = Tint(Palette.blue, Palette.purple, strength: 0.24)

    let store: AgentsStore
    let isAnsweringOff: Bool
    let open: (Session) -> Void

    var body: some View {
        let rows = store.rows, notes = store.notes(isAnsweringOff: isAnsweringOff)
        let waiting = rows.filter { $0.status == .waiting }, others = rows.filter { $0.status != .waiting }
        VStack(spacing: TileSurface.spacing) {
            if !waiting.isEmpty { list(waiting).onTile(.waiting) }
            if !others.isEmpty || !notes.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    list(others)
                    NoteLines(notes: notes).padding(.bottom, notes.isEmpty ? 0 : 6)
                }
                .onTile(Self.tint)
            }
        }
    }

    private func list(_ rows: [SessionRow]) -> some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in SessionEntry(row: row) { open(row.session) }.transition(.opacity) }
        }
        .padding(.vertical, rows.isEmpty ? 0 : 4)
    }
}
