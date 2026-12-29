import CodeHosts
import HubKit
import HubStyle
import SwiftUI

extension ModuleTile {
    /// `nil` when there is nothing to show.
    static func code(_ store: CodeStore) -> ModuleTile? {
        guard let summary = store.summary else { return nil }
        return ModuleTile(id: "code", width: .full, tint: summary.kind.tint, opensPage: true, label: { summary.spoken(at: .now) }, putAway: { store.putAway(summary.front) }) { _ in
            CodeTile(summary: summary).task { await store.watch() }
        }
    }
}

/// One line for all requests and builds. While it is on the screen they are kept up to date.
struct CodeTile: View {
    let summary: CodeSummary
    @Environment(\.yieldsTrailingEdge) private var yieldsTrailingEdge

    var body: some View {
        HStack(spacing: 10) {
            switch summary.front {
            case .row(let row): RowFront(row: row)
            case .notes(let lines): NotesFront(lines: lines)
            }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                ForEach(summary.counts) { Pill($0.kind.symbol, $0.number.formatted(), $0.kind.color) }
            }
            .opacity(yieldsTrailingEdge ? 0 : 1)
        }
        .padding(.horizontal, 12)
        .frame(height: 50)
        .accessibilityHidden(true) // the tile says it
    }
}

private struct RowFront: View {
    let row: CodeRow

    var body: some View {
        row.front.badge(in: row.kind, size: 26)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) { // the state is short and stays whole, the title takes what is left
                Text(row.front.state.title).font(.system(size: 13, weight: .semibold)).fixedSize()
                Text(row.item.title).font(.system(size: 11.5)).foregroundStyle(.quiet)
            }
            TimelineView(.periodic(from: .now, by: 30)) { context in // the time goes on
                HStack(spacing: 0) {
                    Text(row.shortPlace).truncationMode(.middle)
                    Text(" · \(row.front.time(at: context.date))").monospacedDigit().fixedSize()
                }
            }
            .font(.system(size: 11))
            .foregroundStyle(.quiet)
        }
        .lineLimit(1)
        .help(row.item.title) // a long one is cut
    }
}

private struct NotesFront: View {
    let lines: [String]

    var body: some View {
        Badge(CodeNotes.symbol, CodeGroup.Kind.rest.plate, size: 26)
        VStack(alignment: .leading, spacing: 0) {
            Text("Code").font(.system(size: 13, weight: .semibold))
            Text(lines.joined(separator: " · ")).font(.system(size: 11)).foregroundStyle(.quiet)
        }
        .lineLimit(1)
    }
}
