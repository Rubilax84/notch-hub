import HubStyle
import LoadCore
import SwiftUI

/// Half a tile: the processor now and in the last minute, how hot it is, and the first to blame. When the Mac chokes it says why.
struct LoadTile: View {
    let store: LoadStore
    let strain: StrainStore

    var body: some View {
        // Until the first sample is there, in a few hundredths of a second, the places are kept as on most Macs.
        let sample = store.sample ?? .expected, dials = sample.dials(), colors = strain.shown?.colors ?? Dial.Kind.processor.colors
        ZStack(alignment: .bottom) {
            Wave(store.lastMinute.wave, turn: store.turn, colors: colors)
                .frame(height: 50)
                .padding(.bottom, 31)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 4) {
                    TileHead(strain.shown?.symbol ?? "cpu.fill", strain.shown?.name ?? "Mac", colors[0])
                    Spacer(minLength: 0)
                    if let heat = dials.first(where: { $0.kind == .heat }) { Pill(heat.kind.symbol, heat.line.text, Palette.orange) }
                }
                .frame(height: 21)
                if dials.contains(where: { $0.kind == .processor }) { PercentText(share: sample.processor.value) }
                if dials.isEmpty, sample.jobs == .missing { Text("It tells no figures").font(.system(size: 11.5)).foregroundStyle(.quiet) }
                Spacer(minLength: 0)
                if let job = sample.jobs.value?.first { Culprit(job: job) }
            }
            .padding(12)
        }
        .frame(minHeight: 150, maxHeight: .infinity)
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
                .rolls(with: share)
            if share != nil { Text("%").font(.system(size: 17, weight: .bold, design: .rounded)).foregroundStyle(.quiet) }
        }
        .frame(height: 40)
        .shadow(color: .black.opacity(0.5), radius: 3) // the wave may pass behind it
    }
}

private struct Culprit: View {
    let job: Job

    var body: some View {
        HStack(spacing: 6) {
            Text(job.name).font(.system(size: 11.5, weight: .semibold)).truncationMode(.middle)
            Spacer(minLength: 0)
            Text(job.coresText()).font(.system(size: 11)).rolls(with: job.share).foregroundStyle(.quiet).fixedSize()
        }
        .lineLimit(1)
        .shadow(color: .black.opacity(0.6), radius: 3)
    }
}
