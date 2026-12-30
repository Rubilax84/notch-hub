import HubStyle
import Limits
import SwiftUI

/// A tile for each agent and login with all of its windows.
struct LimitsPage: View {
    let store: LimitsStore

    var body: some View {
        VStack(spacing: TileSurface.spacing) {
            if store.lines.isEmpty {
                Text(store.silence)
                    .font(.system(size: 12))
                    .foregroundStyle(.quiet)
                    .padding(12)
                    .onTile(LimitsPage.tint)
            } else {
                TimelineView(.periodic(from: .now, by: 30)) { context in // the age goes on
                    VStack(spacing: TileSurface.spacing) {
                        ForEach(store.lines) { line in
                            OwnerTile(words: LimitWords(line: line, now: context.date), windows: store.windows[line.owner] ?? [], isFirst: line.id == store.lines.first?.id)
                                .transition(.opacity)
                        }
                        ForEach(store.mute, id: \.self) { MuteTile(owner: $0).transition(.opacity) }
                    }
                }
            }
        }
        .task { await store.watch() }
    }

    static let tint = Tint(Palette.purple, Palette.pink, strength: 0.24)
}

private struct OwnerTile: View {
    let words: LimitWords
    let windows: [LimitWindow]
    let isFirst: Bool

    var body: some View {
        let owner = words.line.owner
        HStack(alignment: .top, spacing: 12) {
            LimitRings(owner: owner, line: words.line, size: 48)
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(owner.agent).font(.system(size: 13.5, weight: .semibold)).fixedSize()
                    if let profile = owner.profile { Text(profile).font(.system(size: 12)).foregroundStyle(.quiet) }
                    Spacer(minLength: 0)
                    if let heading = words.heading(isFirst: isFirst) { Text(heading).font(.system(size: 11)).foregroundStyle(.quiet).fixedSize() }
                }
                ForEach(windows, id: \.self) { window in
                    WindowRow(window: window, reset: words.reset(of: window), colors: AgentColors.colors(of: owner))
                }
            }
            .lineLimit(1)
        }
        .padding(12)
        .onTile(LimitsPage.tint)
        .help([owner.agent, owner.profile].compactMap(\.self).joined(separator: " ")) // a long name is cut
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words.spoken(windows))
    }
}

/// One that was asked and gave no figure.
private struct MuteTile: View {
    let owner: LimitOwner

    var body: some View {
        HStack(spacing: 12) {
            LimitRings(owner: owner, line: nil, size: 48)
            Text(owner.agent).font(.system(size: 13.5, weight: .semibold)).fixedSize()
            if let profile = owner.profile { Text(profile).font(.system(size: 12)).foregroundStyle(.quiet) }
            Spacer(minLength: 0)
            Text(LimitEntry.unknown).font(.system(size: 11)).foregroundStyle(.quiet).fixedSize()
        }
        .lineLimit(1)
        .padding(12)
        .onTile(LimitsPage.tint)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LimitEntry(owner: owner, words: nil).spoken)
    }
}

/// One window: what it is, how much of it is used, and when it starts anew.
private struct WindowRow: View {
    let window: LimitWindow
    let reset: String?
    let colors: [Color]

    var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(window.name()).font(.system(size: 11.5, weight: .medium))
                Spacer(minLength: 0)
                if let reset { Text(reset).font(.system(size: 11)).foregroundStyle(.quiet) }
                PercentText(window: window, size: 12).frame(minWidth: 36, alignment: .trailing)
            }
            Bar(window.share, window.warning ?? colors)
        }
    }
}
