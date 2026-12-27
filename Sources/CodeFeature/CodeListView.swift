import CodeHosts
import SwiftUI

/// What needs the user, and the others behind a number. While it is on the screen it is kept up to date.
struct CodeListView: View {
    let store: CodeStore
    let open: (CodeLink) -> Void
    @State private var isUnfolded = false

    var body: some View {
        VStack(spacing: 0) {
            let list = store.list
            rows(list.front)
            if !list.rest.isEmpty {
                FoldButton(count: list.rest.count, isAll: list.front.isEmpty, isUnfolded: $isUnfolded)
                if isUnfolded { rows(list.rest) }
            }
            let notes = CodeNotes(store.troubles).lines
            if !notes.isEmpty { NoteLines(lines: notes) }
        }
        .padding(8)
        .task { await store.watch() }
    }

    private func rows(_ rows: [CodeRow]) -> some View {
        ForEach(rows) { row in
            CodeRowView(row: row, hasHost: store.hasSeveralHosts) { row.item.link.map(open) }.transition(.opacity)
        }
    }
}

private struct CodeRowView: View {
    let row: CodeRow
    let hasHost: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) { // in line with the rows of the sessions
                Image(systemName: row.state.symbol)
                    .foregroundStyle(row.state.color)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.item.title).fontWeight(.medium)
                    Text(row.place(withHost: hasHost)).font(.subheadline).foregroundStyle(.secondary).truncationMode(.middle)
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(row.state.title)
                    TimelineView(.periodic(from: .now, by: 30)) { context in Text(row.time(at: context.date)) }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize()
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
        }
        .buttonStyle(RowButtonStyle())
        .allowsHitTesting(row.item.link != nil) // one without a page looks like the others, and does nothing
        .help(row.item.title) // a long one is cut
        .accessibilityElement(children: .combine)
        .accessibilityHint(row.item.link == nil ? "" : "Opens its page")
    }
}

/// "5 more", and all of them under it. It does not say that they are fine: a state nobody knows is among them too.
private struct FoldButton: View {
    let count: Int
    /// There is nothing above it that it could be more than.
    let isAll: Bool
    @Binding var isUnfolded: Bool

    var body: some View {
        Button { withAnimation(.smooth(duration: 0.32)) { isUnfolded.toggle() } } label: {
            HStack(spacing: 10) {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .rotationEffect(.degrees(isUnfolded ? 90 : 0))
                    .frame(width: 20)
                Text(isAll ? "\(count) \(count == 1 ? "item" : "items")" : "\(count) more")
                Spacer(minLength: 0)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .frame(height: 30)
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityValue(isUnfolded ? "Expanded" : "Collapsed")
    }
}

/// As under the list of sessions.
private struct NoteLines: View {
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(lines, id: \.self) { line in
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle").frame(width: 20).accessibilityHidden(true)
                    Text(line)
                }
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}
