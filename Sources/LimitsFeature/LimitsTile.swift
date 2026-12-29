import HubStyle
import Limits
import SwiftUI

/// Half a tile: rings for those nearest to their limit. While it is on the screen the figures are kept up to date.
struct LimitsTile: View {
    static let room = 4
    let store: LimitsStore

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in // the age goes on
            let shown = store.lines.prefix(Self.room).map { LimitWords(line: $0, now: context.date) }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    TileHead("gauge.with.needle.fill", "Limits", Palette.lilac)
                    if !shown.isEmpty { Text(LimitWords.unit).font(.system(size: 10.5)).foregroundStyle(.quiet) }
                    Spacer(minLength: 0)
                    if let note = Self.note(shown, of: store.lines.count) { Text(note).font(.system(size: 10.5)).foregroundStyle(.quiet).lineLimit(1) }
                }
                .frame(height: 21)
                switch shown.count {
                case 0: Text(store.silence).font(.system(size: 11.5)).foregroundStyle(.quiet)
                case 1: AgentRow(words: shown[0], size: 72)
                case 2: ForEach(shown, id: \.line.id) { AgentRow(words: $0, size: 42) }
                default: AgentGrid(shown: shown)
                }
            }
            .padding(12)
        }
        .frame(minHeight: 150, maxHeight: .infinity, alignment: .top)
        .accessibilityHidden(true) // the tile is one button, and says it all
        .task { await store.watch() }
    }

    /// What the rings do not tell: how old the oldest of them is, once that matters, or else that there are more.
    static func note(_ shown: [LimitWords], of count: Int) -> String? {
        let old = shown.filter { $0.age != nil }.min { ($0.line.asOf ?? .distantFuture) < ($1.line.asOf ?? .distantFuture) }
        return old?.age ?? (count > shown.count ? "\(count - shown.count) more" : nil)
    }
}

/// Room for all of it, while there are only one or two.
private struct AgentRow: View {
    let words: LimitWords
    /// Of the rings; the figure grows with them.
    let size: CGFloat

    var body: some View {
        HStack(spacing: 10) {
            LimitRings(line: words.line, size: size)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    PercentText(window: words.line.front, size: size / 3)
                    Text(words.line.owner.shortName).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.quiet)
                }
                if let reset = words.reset { Text(reset).font(.system(size: 10.5)).foregroundStyle(.quiet) }
            }
            .lineLimit(1)
        }
    }
}

private struct AgentGrid: View {
    let shown: [LimitWords]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 2), GridItem(.flexible())], spacing: 8) {
            ForEach(shown, id: \.line.id) { words in
                HStack(spacing: 5) {
                    LimitRings(line: words.line, size: 40)
                    VStack(alignment: .leading, spacing: 0) {
                        PercentText(window: words.line.front)
                        Text(words.line.owner.shortName)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.quiet)
                            .minimumScaleFactor(0.8) // "Antigravity" beside a ring in a quarter of the tile
                    }
                    .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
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
