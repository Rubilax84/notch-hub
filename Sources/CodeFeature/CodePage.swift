import CodeHosts
import HubStyle
import NotchShell
import SwiftUI

/// All requests and builds in groups, what needs the user first. While it is on the screen it is kept up to date.
struct CodePage: View {
    let store: CodeStore
    let open: (CodeLink) -> Void

    var body: some View {
        let groups = store.list.groups, notes = CodeNotes(store.troubles).lines
        VStack(spacing: TileSurface.spacing) {
            ForEach(groups) { group in
                Group {
                    if group.kind == .rest {
                        RestTile(rows: group.rows, isAll: groups.count == 1, hasHost: store.hasSeveralHosts, open: open)
                    } else {
                        GroupTile(group: group, hasHost: store.hasSeveralHosts, open: open)
                    }
                }
                .onTile(group.kind.tint)
                .transition(.opacity)
            }
            if !notes.isEmpty { NoteLines(lines: notes).onTile(CodeGroup.Kind.rest.tint).transition(.opacity) }
        }
        .task { await store.watch() }
    }
}

private struct GroupTile: View {
    let group: CodeGroup
    let hasHost: Bool
    let open: (CodeLink) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            TileHead(group.kind.symbol, group.kind.title, group.kind.color)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 12)
                .padding(.top, 10)
            Entries(rows: group.rows, hasHost: hasHost, open: open)
        }
        .padding(.bottom, 4)
    }
}

/// "Everything else" and how many, and all of them under it. It does not say that they are fine: a state nobody knows is among them too.
private struct RestTile: View {
    let rows: [CodeRow]
    let hasHost: Bool
    let open: (CodeLink) -> Void
    @State private var isUnfolded: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// With `isAll` there is nothing else on the page, so it begins unfolded: nobody comes to see only a number.
    init(rows: [CodeRow], isAll: Bool, hasHost: Bool, open: @escaping (CodeLink) -> Void) {
        self.rows = rows
        self.hasHost = hasHost
        self.open = open
        _isUnfolded = State(initialValue: isAll)
    }

    var body: some View {
        VStack(spacing: 0) {
            Button { withAnimation(reduceMotion ? nil : Motion.change) { isUnfolded.toggle() } } label: {
                HStack(spacing: 8) {
                    TileHead(CodeGroup.Kind.rest.symbol, CodeGroup.Kind.rest.title, CodeGroup.Kind.rest.color)
                    Spacer(minLength: 0)
                    Text(rows.count.formatted()).font(.system(size: 12, weight: .semibold, design: .rounded)).figure()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.quiet)
                        .rotationEffect(.degrees(isUnfolded ? 90 : 0))
                }
                .padding(.horizontal, 8)
                .frame(height: 32)
            }
            .buttonStyle(RowButtonStyle())
            .accessibilityLabel("\(CodeGroup.Kind.rest.title), \(rows.count)")
            .accessibilityValue(isUnfolded ? "Expanded" : "Collapsed")
            .padding(.horizontal, 4)
            if isUnfolded { Entries(rows: rows, hasHost: hasHost, open: open).transition(.opacity) }
        }
        .padding(.vertical, 4)
    }
}

private struct Entries: View {
    let rows: [CodeRow]
    let hasHost: Bool
    let open: (CodeLink) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(rows) { CodeEntry(row: $0, hasHost: hasHost, open: open).transition(.opacity) }
        }
    }
}

private struct NoteLines: View {
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(lines, id: \.self) { line in
                HStack(spacing: 10) { // in line with the rows
                    Image(systemName: CodeNotes.symbol).frame(width: 24).accessibilityHidden(true)
                    Text(line)
                }
                .frame(height: 26)
            }
        }
        .font(.system(size: 11.5))
        .foregroundStyle(.quiet)
        .lineLimit(1)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
    }
}
