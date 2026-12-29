import Core
import HubStyle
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
            if !row.isElsewhere {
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

struct MoreWaiting: View {
    let words: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: SessionRow.Status.waiting.symbol).foregroundStyle(SessionRow.Status.waiting.color)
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
    let more: Int
    let notes: [String]
    let open: (Session) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { row in
                SessionLine(row: row) { open(row.session) }.transition(.opacity)
            }
            Group {
                if more > 0 { Text("\(more) more").font(.system(size: 11.5)).foregroundStyle(.quiet).padding(.leading, 46).frame(height: 24) }
                NoteLines(notes: notes)
            }
            .accessibilityHidden(true) // the tile says it
        }
        .padding(.vertical, 4)
    }
}
