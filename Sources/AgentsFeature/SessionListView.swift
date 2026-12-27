import Core
import NotchShell
import SwiftUI

/// As tall as its rows: the hub scrolls.
public struct SessionListView: View {
    private let store: AgentsStore
    private let isAnsweringOff: Bool
    private let open: (Session) -> Void
    private static let rowHeight: CGFloat = 46

    public init(store: AgentsStore, isAnsweringOff: Bool, open: @escaping (Session) -> Void) {
        self.store = store
        self.isAnsweringOff = isAnsweringOff
        self.open = open
    }

    public var body: some View {
        VStack(spacing: 0) {
            let rows = store.rows
            if !rows.isEmpty {
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        SessionRowView(row: row) { open(row.session) }
                            .frame(height: Self.rowHeight)
                            .transition(.opacity)
                    }
                }
                .padding(8)
            }
            ListNotes(failures: store.failures, isAnsweringOff: isAnsweringOff)
        }
    }
}

private struct SessionRowView: View {
    let row: SessionRow
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: row.status.symbol)
                    .foregroundStyle(row.status.color)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.session.name).fontWeight(.medium)
                    Text(row.session.folder.lastPathComponent).font(.subheadline).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(row.status.title)
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        Text(row.time(at: context.date))
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize()
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(RowButtonStyle())
        .help(row.session.folder.path(percentEncoded: false))
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens this session")
    }
}

extension SessionRow {
    /// How long it has been going on, or how long ago it stopped.
    func time(at now: Date, locale: Locale = .current) -> String {
        let elapsed = now.timeIntervalSince(session.since)
        if elapsed < 60 { return "Just now" }
        switch status {
        case .waiting, .working:
            return Duration.seconds(elapsed).formatted(
                .units(allowed: [.days, .hours, .minutes], width: .abbreviated, maximumUnitCount: 1, fractionalPart: .hide(rounded: .down)).locale(locale)
            )
        case .finished, .idle, .unknown:
            return Date.RelativeFormatStyle(presentation: .numeric, unitsStyle: .abbreviated, locale: locale).format(session.since)
        }
    }
}

extension SessionRow.Status {
    var title: String {
        switch self {
        case .waiting: "Waiting for you"
        case .working: "Working"
        case .finished: "Finished"
        case .idle: "Idle"
        case .unknown: "Unknown"
        }
    }
}
