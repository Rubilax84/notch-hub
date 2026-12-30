import Core
import HubStyle
import SwiftUI

/// Every session, also those that the overview only counts: those that wait first, and what does not work.
struct SessionPage: View {
    static let tint = Tint(Palette.blue, Palette.purple, strength: 0.24)

    let store: AgentsStore
    let isAnsweringOff: Bool
    let open: (Session) -> Void

    var body: some View {
        let rows = store.rows + store.resting, notes = store.notes(isAnsweringOff: isAnsweringOff)
        let waiting = rows.filter { $0.status == .waiting }, asking = rows.filter { $0.question != nil }, others = rows.filter { $0.status != .waiting && $0.question == nil }
        VStack(spacing: TileSurface.spacing) {
            if !waiting.isEmpty { list(waiting).onTile(.waiting) }
            ForEach(asking) { row in
                if let step = row.question?.step {
                    QuestionTile(row: row, step: step) { open(row.session) }
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel(row.questionWords)
                        .accessibilityActions { Button("Clear") { store.clear([row]) } }
                        .fadesBeforeButton()
                        .putAwayOnHover { store.clear([row]) }
                        .onTile(.waiting)
                        .transition(.opacity)
                }
            }
            if !others.isEmpty || !notes.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    list(others)
                    NoteLines(notes: notes).padding(.bottom, notes.isEmpty ? 0 : 6)
                }
                .onTile(Self.tint)
            }
        }
    }

    /// Only the rows in sight are made. The height is told beforehand, since the hub is as tall as its page.
    private func list(_ rows: [SessionRow]) -> some View {
        let done = ClearResultsButton.results(in: rows), last = ClearResultsButton.title(for: done) == nil ? nil : done.last?.id
        return LazyVStack(spacing: 0) {
            ForEach(rows) { row in
                VStack(alignment: .trailing, spacing: 0) {
                    SessionEntry(row: row) { store.clear([row]) } action: { open(row.session) }
                    if row.id == last { ClearResultsButton(done) { store.clear(done) } } // right below what it takes away
                }
                .transition(.opacity)
            }
        }
        .frame(height: CGFloat(rows.count) * SessionEntry.height + (last == nil ? 0 : ClearResultsButton.height), alignment: .top)
        .padding(.vertical, rows.isEmpty ? 0 : 4)
    }
}
