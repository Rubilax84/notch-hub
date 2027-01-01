import Core
import HubStyle
import NotchShell
import SwiftUI

/// One session that waits for the user.
struct WaitingTile: View {
    let row: SessionRow
    let open: () -> Void

    var body: some View {
        HStack(spacing: 11) {
            Badge(row.status.symbol, row.status.plate, size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(row.session.name).font(.system(size: 14, weight: .semibold))
                Text("\(row.session.id.source.called) is waiting for you · \(row.project)").font(.system(size: 11.5)).foregroundStyle(.quiet)
            }
            .lineLimit(1)
            .accessibilityHidden(true) // the tile says it
            Spacer(minLength: 0)
            TimelineView(.periodic(from: row.session.since, by: 60)) { context in // once a minute, as it changes
                if let lasted = row.session.since.lasted(until: context.date) {
                    Text(lasted).font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(.quiet).fixedSize()
                }
            }
            .accessibilityHidden(true) // the tile says it
            if row.opens {
                Button("Open", action: open)
                    .buttonStyle(PillButtonStyle())
                    .accessibilityLabel("Open \(row.session.name)")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 56)
        .help(row.session.path)
    }
}

/// One line for sessions of one kind that there is no more to say of.
struct CountTile: View {
    let status: SessionRow.Status
    let words: String

    var body: some View {
        let isUnderTiles = status == .waiting
        HStack(spacing: isUnderTiles ? 11 : 10) { // the words begin where those above do: of the tiles that wait, or of the sessions
            Image(systemName: status.symbol).foregroundStyle(status.color).frame(width: isUnderTiles ? 34 : 24)
            Text(words)
        }
        .font(.system(size: 12, weight: .semibold))
        .padding(.horizontal, 12)
        .frame(height: 32)
        .accessibilityHidden(true) // the tile says it
    }
}

/// All that do not wait, each a line, and what does not work.
struct OthersTile: View {
    let rows: ArraySlice<SessionRow>
    /// How many are not in sight.
    let more: String?
    let notes: [ListNote]
    let clear: ([SessionRow]) -> Void
    let open: (Session) -> Void

    var body: some View {
        let done = ClearResultsButton.results(in: rows), clearsSeveral = ClearResultsButton.title(for: done) != nil
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { row in
                SessionLine(row: row) { clear([row]) } action: { open(row.session) }.transition(.opacity)
            }
            if more != nil || clearsSeveral {
                HStack(spacing: 0) {
                    if let more { Text(more).font(.system(size: 11.5)).foregroundStyle(.quiet).padding(.leading, 46).accessibilityHidden(true) } // the tile says it
                    Spacer(minLength: 0)
                    ClearResultsButton(done) { clear(done) }
                }
                .frame(height: ClearResultsButton.height)
            }
            NoteLines(notes: notes).accessibilityHidden(true) // the tile says it
        }
        .padding(.vertical, 4)
    }
}
