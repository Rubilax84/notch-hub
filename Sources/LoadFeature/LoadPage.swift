import HubStyle
import KeepAwake
import LoadCore
import NotchShell
import SwiftUI

/// Four dials, the last minute, the dials behind the first, the heaviest jobs, and whether the Mac may fall asleep.
struct LoadPage: View {
    let store: LoadStore
    let strain: StrainStore
    let awake: AwakeKeeper

    var body: some View {
        let sample = store.sample ?? .expected, dials = sample.dials(), innerDials = sample.innerDials()
        VStack(spacing: TileSurface.spacing) {
            if let strain = strain.shown { StrainNote(strain: strain, holder: sample.memoryHolder.value).transition(.opacity) }
            if !dials.isEmpty { DialRow(dials: dials) }
            if sample.processor != .missing { MinuteGraph(lastMinute: store.lastMinute) }
            if !innerDials.isEmpty { DialRow(dials: innerDials) }
            if sample.jobs != .missing { JobList(jobs: sample.jobs.value ?? []) }
            if let silence = sample.silence {
                Text(silence).font(.system(size: 12)).foregroundStyle(.quiet).padding(12).onTile(DialRow.tint)
            }
            AwakeTile(keeper: awake)
        }
        .task { await store.look() }
    }
}

extension LoadSample {
    /// Every figure awaited.
    static let expected: LoadSample = {
        var sample = LoadSample()
        (sample.macPower, sample.processor, sample.temperature, sample.memory, sample.jobs) = (.pending, .pending, .pending, .pending, .pending)
        return sample
    }()
}

/// Why the closed notch shows a symbol, in words, and who is to blame where only memory tells it: the busiest are in the list below.
private struct StrainNote: View {
    let strain: Strain
    let holder: MemoryHolder?

    var body: some View {
        let holder = strain.isOfMemory ? holder : nil
        HStack(spacing: 11) {
            Badge(strain.symbol, strain.colors, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(strain.title).font(.system(size: 14, weight: .semibold))
                if let holder {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("Most is used by").font(.system(size: 12)).foregroundStyle(.quiet).fixedSize()
                        NameLine(holder.name, in: holder.project, size: 12)
                    }
                } else {
                    Text(strain.meaning).font(.system(size: 12)).foregroundStyle(.quiet)
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let holder {
                Text(holder.text()).font(.system(size: 18, weight: .bold, design: .rounded)).figure().foregroundStyle(strain.colors[0]).fixedSize()
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 58)
        .onTile(strain.tint)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(strain.spoken(holder: holder))
    }
}

private struct DialRow: View {
    static let tint = Tint(Palette.cyan, Palette.blue, strength: 0.2)
    let dials: [Dial]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(dials) { dial in
                VStack(spacing: 5) {
                    ZStack {
                        Ring(dial.share, dial.colors, width: 7, halo: dial.level.ring?.first)
                        VStack(spacing: 1) {
                            Image(systemName: dial.kind.symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(dial.colors[0])
                            Text(dial.line.text)
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .figure()
                                .minimumScaleFactor(0.7)
                                .frame(maxWidth: 52)
                            if let detail = dial.detail { Text(detail).font(.system(size: 9, weight: .medium, design: .rounded)).figure().foregroundStyle(.quiet) }
                        }
                    }
                    .frame(width: 72, height: 72)
                    Text(dial.line.title).font(.system(size: 11, weight: .medium)).foregroundStyle(.quiet)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(dial.line.title)
                .accessibilityValue(dial.spoken)
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .onTile(Self.tint)
    }
}

private struct MinuteGraph: View {
    private static let head: CGFloat = 16
    let lastMinute: LastMinute

    var body: some View {
        let peak = lastMinute.peak()
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TileHead("waveform.path.ecg", "Last minute", Palette.cyan)
                Spacer()
                if let peak {
                    Text("peak \(peak)").font(.system(size: 11, weight: .medium)).figure().foregroundStyle(.quiet)
                }
            }
            .frame(height: Self.head)
            .padding(.horizontal, 12)
            Wave(lastMinute.wave, colors: [Palette.red, Palette.yellow, Palette.green, Palette.cyan])
                .background { GraphGrid(columns: 24, rows: 4, above: Self.head + 20, below: 12) } // a quarter of the processor, 2.5 s
        }
        .padding(.vertical, 12)
        .frame(height: 112)
        .onTile(Tint(Palette.blue, Palette.cyan, strength: 0.2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Last minute")
        .accessibilityValue(peak.map { "Peak \($0)" } ?? "")
    }
}

/// It always has the height of a full list, or the hub would grow and shrink from one second to the next.
struct JobList: View {
    static let tint = Tint(Palette.orange, Palette.purple, strength: 0.17)
    let jobs: [Job]
    private static let rowHeight: CGFloat = 38, spacing: CGFloat = 2

    var body: some View {
        // The heaviest fills its bar, unless it is a trifle itself.
        let most = max(jobs.first?.share ?? 0, 1)
        VStack(spacing: Self.spacing) {
            ForEach(jobs) { job in JobRow(job: job, most: most, isFirst: job.id == jobs.first?.id).frame(height: Self.rowHeight) }
        }
        .frame(maxWidth: .infinity, minHeight: Self.rowHeight * CGFloat(Job.limit) + Self.spacing * CGFloat(Job.limit - 1), alignment: .top)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .onTile(Self.tint)
    }
}

private struct JobRow: View {
    let job: Job
    let most: Double
    /// Only this one has the unit beside its number.
    let isFirst: Bool

    var body: some View {
        HStack(spacing: 10) {
            Badge(job.kind.symbol, job.kind.colors)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    NameLine(job.name, in: job.project, size: 12.5).frame(maxWidth: .infinity, alignment: .leading)
                    Text(job.coresText(withUnit: isFirst))
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .figure()
                        .foregroundStyle(job.kind.colors[0])
                        .fixedSize()
                }
                Bar(job.share / most, job.kind.colors)
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(job.spoken())
    }
}
