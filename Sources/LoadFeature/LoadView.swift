import LoadCore
import NotchShell
import SwiftUI

/// A row of figures with the last minute, what lies behind them on a click, and the heaviest jobs.
struct LoadView: View {
    let store: LoadStore
    let strain: StrainStore
    @State private var isUnfolded = false

    var body: some View {
        // Until the first sample is there, in a few hundredths of a second, the places are kept as on most Macs.
        let sample = store.sample ?? .expected, figures = sample.headlines()
        VStack(alignment: .leading, spacing: 0) {
            if let strain = strain.shown { StrainLine(strain: strain).transition(.opacity) }
            Button {
                withAnimation(Motion.change) { isUnfolded.toggle() }
            } label: {
                FigureRow(figures: figures, lastMinute: store.lastMinute, isUnfolded: isUnfolded)
            }
            .buttonStyle(RowButtonStyle())
            .accessibilityLabel("Mac load")
            .accessibilityValue(figures.filter { $0.text != Line.awaited }.map { "\($0.title) \($0.text)" }.joined(separator: ", "))
            .accessibilityHint(isUnfolded ? "Hides details" : "Shows details")
            if isUnfolded { DetailGrid(lines: sample.details()).transition(.opacity) }
            if sample.jobs != .missing { JobList(jobs: sample.jobs.value ?? []) }
        }
        .padding(8)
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

/// Why the closed notch shows a gauge, in words.
private struct StrainLine: View {
    let strain: Strain

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: strain.symbol).foregroundStyle(.yellow).accessibilityHidden(true)
            Text(strain.title)
        }
        .font(.subheadline.weight(.medium))
        .padding(.horizontal, 12)
        .padding(.top, 6)
    }
}

private struct FigureRow: View {
    let figures: [Line]
    let lastMinute: LastMinute
    let isUnfolded: Bool

    var body: some View {
        HStack(spacing: 10) {
            ForEach(figures) { figure in
                VStack(alignment: .leading, spacing: 1) {
                    Text(figure.text).font(.title3.weight(.semibold)).monospacedDigit()
                    Text(figure.title).font(.caption).foregroundStyle(.secondary)
                }
                .fixedSize()
                .frame(minWidth: 58, alignment: .leading)
            }
            MinuteGraph(lastMinute: lastMinute).frame(height: 30).frame(maxWidth: .infinity)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .rotationEffect(.degrees(isUnfolded ? 90 : 0))
        }
        .padding(.horizontal, 12)
        .frame(height: 52)
    }
}

/// Two columns of small lines.
private struct DetailGrid: View {
    let lines: [Line]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 20), GridItem(.flexible())], spacing: 5) {
            ForEach(lines) { line in
                HStack(spacing: 6) {
                    Text(line.title).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Text(line.text).monospacedDigit()
                }
                .lineLimit(1)
                .accessibilityElement(children: .combine)
            }
        }
        .font(.subheadline)
        .padding(.horizontal, 12)
        .padding(.top, 2)
        .padding(.bottom, 8)
    }
}

/// It always has the height of a full list, or the hub would grow and shrink from one second to the next.
private struct JobList: View {
    let jobs: [Job]
    private static let rowHeight: CGFloat = 24

    var body: some View {
        VStack(spacing: 0) {
            ForEach(jobs) { job in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    JobName(job: job).frame(maxWidth: .infinity, alignment: .leading)
                    Text(job.shareText()).monospacedDigit().foregroundStyle(.secondary).fixedSize()
                }
                .lineLimit(1)
                .frame(height: Self.rowHeight)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(job.spoken())
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: Self.rowHeight * CGFloat(Job.limit), alignment: .top)
    }
}

/// The project gives way: it is cut first, and left out where nothing readable would remain of it.
private struct JobName: View {
    let job: Job
    private static let readable: CGFloat = 60

    var body: some View {
        ViewThatFits(in: .horizontal) {
            if let project = job.project {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    name.fixedSize()
                    Text(project).font(.subheadline).foregroundStyle(.secondary)
                        .frame(minWidth: Self.readable, idealWidth: Self.readable, maxWidth: .infinity, alignment: .leading)
                }
            }
            name.truncationMode(.middle)
        }
    }

    private var name: some View { Text(job.name).fontWeight(.medium) }
}
