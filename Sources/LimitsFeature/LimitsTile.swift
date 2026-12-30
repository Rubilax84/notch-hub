import HubStyle
import Limits
import SwiftUI

/// Half a tile: rings for those nearest to their limit. While it is on the screen the figures are kept up to date.
struct LimitsTile: View {
    static let room = 4
    let store: LimitsStore

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in // the age goes on
            let shown = Array(store.entries(at: context.date).prefix(Self.room))
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    TileHead("gauge.with.needle.fill", "Limits", Palette.lilac)
                    if !store.lines.isEmpty { Text(LimitWords.unit).font(.system(size: 10.5)).foregroundStyle(.quiet) }
                    Spacer(minLength: 0)
                    if let note = Self.note(shown.compactMap(\.words), of: store.lines.count + store.mute.count, shown: shown.count) { Text(note).font(.system(size: 10.5)).foregroundStyle(.quiet).lineLimit(1) }
                }
                .frame(height: 21)
                switch store.lines.isEmpty ? 0 : shown.count {
                case 0: Text(store.silence).font(.system(size: 11.5)).foregroundStyle(.quiet)
                case 1: AgentRow(entry: shown[0], size: 72)
                case 2: ForEach(shown) { AgentRow(entry: $0, size: 42) }
                default: AgentGrid(shown: shown)
                }
            }
            .padding(12)
        }
        .frame(minHeight: TileSurface.halfHeight, maxHeight: .infinity, alignment: .top)
        .accessibilityHidden(true) // the tile is one button, and says it all
        .task { await store.watch() }
    }

    /// What the rings do not tell: how old the oldest of them is, once that matters, or else that there are more.
    static func note(_ words: [LimitWords], of count: Int, shown: Int) -> String? {
        let old = words.filter { $0.age != nil }.min { ($0.line.asOf ?? .distantFuture) < ($1.line.asOf ?? .distantFuture) }
        return old?.age ?? (count > shown ? "\(count - shown) more" : nil)
    }
}

/// Room for all of it, while there are only one or two.
private struct AgentRow: View {
    let entry: LimitEntry
    /// Of the rings; the figure grows with them.
    let size: CGFloat

    var body: some View {
        HStack(spacing: 10) {
            LimitRings(owner: entry.owner, line: entry.words?.line, size: size)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if let words = entry.words { PercentText(window: words.line.front, size: size / 3) }
                    Text(entry.owner.shortName).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.quiet)
                }
                if let reset = entry.words.map(\.reset) ?? LimitEntry.unknown { Text(reset).font(.system(size: 10.5)).foregroundStyle(.quiet) }
            }
            .lineLimit(1)
        }
    }
}

/// Two beside each other. The room between them is larger than that between a ring and its own words, or a name would seem to belong to the next ring.
struct AgentGrid: View {
    let shown: [LimitEntry]

    var body: some View {
        TwoColumns(gap: 12) {
            column(0)
            column(1)
        }
        .padding(.top, 6)
    }

    private func column(_ start: Int) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(stride(from: start, to: shown.count, by: 2).map { shown[$0] }) { AgentCell(entry: $0) }
        }
    }
}

/// The second begins in the middle, or before it where it needs more room than that. When both together are too wide, the longer one gives way.
struct TwoColumns: Layout {
    let gap: CGFloat

    /// How wide each may be in `width`, by what they would like to be. The first one has all that the second leaves.
    static func widths(_ first: CGFloat, _ second: CGFloat, gap: CGFloat, in width: CGFloat) -> (CGFloat, CGFloat) {
        let room = max(width - gap, 0), half = room / 2
        if first + second <= room { // what is left goes to the smaller one
            let last = max(second, min(half, room - first))
            return (room - last, last)
        }
        let last = second <= half ? second : max(half, room - first)
        return (room - last, last)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }, height = sizes.map(\.height).max() ?? 0
        return CGSize(width: proposal.width ?? sizes.map(\.width).reduce(gap, +), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let wanted = subviews.map { $0.sizeThatFits(.unspecified).width }, (first, second) = Self.widths(wanted[0], wanted[1], gap: gap, in: bounds.width)
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: first, height: bounds.height))
        subviews[1].place(at: CGPoint(x: bounds.minX + first + gap, y: bounds.minY), proposal: ProposedViewSize(width: second, height: bounds.height))
    }
}

private struct AgentCell: View {
    let entry: LimitEntry

    var body: some View {
        HStack(spacing: 6) {
            LimitRings(owner: entry.owner, line: entry.words?.line, size: 34)
            VStack(alignment: .leading, spacing: 0) {
                if let words = entry.words { PercentText(window: words.line.front) } else { Text("–").font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(.quiet) } // no room for words
                Text(entry.owner.shortName).font(.system(size: 10.5, weight: .medium)).foregroundStyle(.quiet).minimumScaleFactor(0.8)
            }
            .lineLimit(1)
        }
    }
}

/// The figure that speaks for the owner. Near its end it has the colour of its ring.
struct PercentText: View {
    let window: LimitWindow
    var size: CGFloat = 14

    var body: some View {
        Text("\(window.percent)%")
            .font(.system(size: size, weight: .bold, design: .rounded))
            .figure()
            .foregroundStyle(window.color)
            .fixedSize()
    }
}
