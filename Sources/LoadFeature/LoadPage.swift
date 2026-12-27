import HubStyle
import LoadCore
import NotchShell
import SwiftUI

/// Four dials, the last minute, the heaviest jobs, and the figures behind the dials.
struct LoadPage: View {
    let store: LoadStore
    let strain: StrainStore

    var body: some View {
        let sample = store.sample ?? .expected, dials = sample.dials(), details = sample.details()
        VStack(spacing: 8) {
            if let strain = strain.shown { StrainNote(strain: strain).transition(.opacity) }
            if !dials.isEmpty { DialRow(dials: dials) }
            if sample.processor != .missing { MinuteGraph(lastMinute: store.lastMinute, turn: store.turn) }
            if sample.jobs != .missing { JobList(jobs: sample.jobs.value ?? []) }
            if !details.isEmpty { DetailGrid(lines: details) }
        }
        .task { await store.look() }
    }
}

extension LoadSample {
    /// Every figure awaited.
    static let expected: LoadSample = {
        var sample = LoadSample()
        (sample.power, sample.processor, sample.temperature, sample.memory, sample.jobs) = (.pending, .pending, .pending, .pending, .pending)
        return sample
    }()
}

/// Why the closed notch shows a symbol, in words.
private struct StrainNote: View {
    let strain: Strain

    var body: some View {
        HStack(spacing: 11) {
            Badge(strain.symbol, strain.colors, size: 34)
            Text(strain.title).font(.system(size: 14, weight: .semibold))
        }
        .padding(.horizontal, 12)
        .frame(height: 56)
        .onTile(strain.tint)
        .accessibilityElement(children: .combine)
    }
}

private struct DialRow: View {
    let dials: [Dial]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(dials) { dial in
                VStack(spacing: 5) {
                    ZStack {
                        Ring(dial.share, dial.kind.colors, width: 7)
                        VStack(spacing: 1) {
                            Image(systemName: dial.kind.symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(dial.kind.colors[0])
                            Text(dial.line.text)
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .rolls(with: dial.line.text)
                                .minimumScaleFactor(0.7)
                                .frame(maxWidth: 52)
                        }
                    }
                    .frame(width: 72, height: 72)
                    Text(dial.line.title).font(.system(size: 11, weight: .medium)).foregroundStyle(.quiet)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(dial.line.title)
                .accessibilityValue(dial.line.text == Line.awaited ? "" : dial.line.text)
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .onTile(Tint(Palette.cyan, Palette.blue, strength: 0.2))
    }
}

private struct MinuteGraph: View {
    let lastMinute: LastMinute
    let turn: Int

    var body: some View {
        let peak = lastMinute.peak()
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TileHead("waveform.path.ecg", "Last minute", Palette.cyan)
                Spacer()
                if let peak {
                    Text("peak \(peak)").font(.system(size: 11, weight: .medium)).rolls(with: peak).foregroundStyle(.quiet)
                }
            }
            .padding(.horizontal, 12)
            Wave(lastMinute.wave, turn: turn, colors: [Palette.red, Palette.yellow, Palette.green, Palette.cyan])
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
                        .rolls(with: job.share)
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

/// Two columns of small lines.
private struct DetailGrid: View {
    let lines: [Line]

    var body: some View {
        Grid(horizontalSpacing: 20, verticalSpacing: 6) {
            ForEach(Array(stride(from: 0, to: lines.count, by: 2)), id: \.self) { start in
                GridRow {
                    DetailLine(line: lines[start])
                    if start + 1 < lines.count { DetailLine(line: lines[start + 1]) } else { Color.clear.frame(height: 1) }
                }
            }
        }
        .font(.system(size: 11))
        .padding(12)
        .onTile(Tint(Palette.grey, Palette.blue, strength: 0.16))
    }
}

private struct DetailLine: View {
    let line: Line

    var body: some View {
        HStack(spacing: 6) {
            Text(line.title).foregroundStyle(.quiet)
            Spacer(minLength: 0)
            Text(line.text).fontWeight(.medium).fontDesign(.rounded).monospacedDigit() // ten small figures that roll each second would cost as much as the rest of the page
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}
