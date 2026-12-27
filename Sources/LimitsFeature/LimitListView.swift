import Limits
import SwiftUI

/// A line for each agent and login. To look at it is what has the figures asked for.
struct LimitListView: View {
    let store: LimitsStore

    var body: some View {
        VStack(spacing: 0) {
            if store.lines.isEmpty {
                Text(store.phase == .answered ? "The agents gave no figures" : "Asking the agents…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
            } else {
                TimelineView(.periodic(from: .now, by: 30)) { context in // the age goes on
                    VStack(spacing: 0) {
                        ForEach(store.lines) { LimitRowView(line: $0, words: LimitWords(line: $0, now: context.date)).transition(.opacity) }
                    }
                }
            }
        }
        .padding(8)
        .task { store.request() }
    }
}

private struct LimitRowView: View {
    let line: LimitLine
    let words: LimitWords

    var body: some View {
        HStack(spacing: 10) { // in line with the rows of the sessions
            Image(systemName: line.front.symbol)
                .foregroundStyle(line.front.color)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(line.owner.agent).fontWeight(.medium).fixedSize()
                    if let profile = line.owner.profile { Text(profile).font(.subheadline).foregroundStyle(.secondary) }
                }
                if let age = words.age { Text(age).font(.subheadline).foregroundStyle(.secondary) }
            }
            .lineLimit(1)
            Spacer(minLength: 4)
            VStack(spacing: 5) {
                if let short = line.short { LimitBar(window: short, isFront: short == line.front) }
                if let long = line.long { LimitBar(window: long, isFront: long == line.front) }
            }
            .frame(width: 104)
            VStack(alignment: .trailing, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if let models = line.front.models { Text(models).font(.subheadline).foregroundStyle(.secondary) }
                    Text("\(line.front.percent)%").monospacedDigit().contentTransition(.numericText(value: Double(line.front.percent))).fixedSize()
                }
                if let reset = words.reset { Text(reset).font(.subheadline).foregroundStyle(.secondary) }
            }
            .lineLimit(1)
            .frame(width: 118, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .frame(height: 46)
        .help([line.owner.agent, line.owner.profile].compactMap(\.self).joined(separator: " ")) // a long name is cut
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words.spoken)
    }
}

/// How much of one window is used. The one that speaks for the agent is the brighter.
private struct LimitBar: View {
    let window: LimitWindow
    let isFront: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    private var color: Color { window.isNear ? window.color : .white.opacity(isFront || contrast == .increased ? 0.9 : 0.5) }

    var body: some View {
        HStack(spacing: 6) {
            Text(window.name(.narrow)).font(.caption2).foregroundStyle(isFront ? .primary : .secondary).frame(width: 30, alignment: .trailing)
            GeometryReader { place in
                Capsule().fill(.white.opacity(contrast == .increased ? 0.4 : 0.16))
                Capsule().fill(color).frame(width: window.percent == 0 ? 0 : max(place.size.height, place.size.width * CGFloat(window.percent) / 100))
            }
            .frame(height: 4)
        }
    }
}
