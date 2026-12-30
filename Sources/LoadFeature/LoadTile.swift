import HubStyle
import KeepAwake
import LoadCore
import SwiftUI

/// Half a tile: the processor now and in the last minute, how hot it is, and the first to blame. When the Mac chokes it says why.
struct LoadTile: View {
    let store: LoadStore
    let strain: StrainStore
    let awake: AwakeKeeper
    private static let wave: CGFloat = 50, foot: CGFloat = 31, height: CGFloat = 150

    /// Its squares are as large as those on the page, also where the tile has a row to itself.
    private var grid: some View {
        GeometryReader { place in
            GraphGrid(columns: max(Int((place.size.width / 18).rounded()), 1), rows: 3, above: Self.height - Self.wave - Self.foot, below: Self.foot)
        }
    }

    var body: some View {
        // Until the first sample is there, in a few hundredths of a second, the places are kept as on most Macs.
        let sample = store.sample ?? .expected, dials = sample.dials(), colors = strain.shown?.colors ?? Dial.Kind.processor.colors
        ZStack(alignment: .bottom) {
            Wave(store.lastMinute.wave, colors: colors)
                .frame(height: Self.wave)
                .background { grid }
                .padding(.bottom, Self.foot)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 0) {
                    TileHead(strain.shown?.symbol ?? "cpu.fill", strain.shown?.name ?? "Mac", colors[0])
                    Spacer(minLength: 4) // more, and half a tile cuts "Mac is overloaded" beside three digits
                    if let heat = dials.first(where: { $0.kind == .heat }) { Pill(heat.kind.symbol, heat.line.text, heat.colors[0]) }
                }
                .frame(height: 21)
                HStack { // the row above is full while the Mac chokes
                    if dials.contains(where: { $0.kind == .processor }) { PercentText(share: sample.processor.value) }
                    if let silence = sample.silence { Text(silence).font(.system(size: 11.5)).foregroundStyle(.quiet) }
                    Spacer(minLength: 0)
                    if awake.state.isHeld { Image(systemName: AwakeTile.symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(.quiet) }
                }
                Spacer(minLength: 0)
                if let culprit = sample.culprit(of: strain.shown) { CulpritLine(culprit: culprit) }
            }
            .padding(12)
        }
        .frame(minHeight: Self.height, maxHeight: .infinity)
        .accessibilityHidden(true) // the tile is one button, and says it all
        .task { await store.look() }
    }
}

private struct PercentText: View {
    let share: Double?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            Text(share.map { ($0 * 100).formatted(.number.precision(.fractionLength(0))) } ?? Line.awaited)
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .figure()
            if share != nil { Text("%").font(.system(size: 17, weight: .bold, design: .rounded)).foregroundStyle(.quiet) }
        }
        .frame(height: 40)
        .shadow(color: .black.opacity(0.5), radius: 3) // the wave may pass behind it
    }
}

private struct CulpritLine: View {
    let culprit: Culprit

    var body: some View {
        HStack(spacing: 6) {
            Text(culprit.name).font(.system(size: 11.5, weight: .semibold)).truncationMode(.middle)
            Spacer(minLength: 0)
            Text(culprit.figure).font(.system(size: 11)).figure().foregroundStyle(.quiet).fixedSize()
        }
        .lineLimit(1)
        .shadow(color: .black.opacity(0.6), radius: 3)
    }
}
