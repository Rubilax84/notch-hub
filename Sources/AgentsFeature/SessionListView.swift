import Core
import NotchShell
import SwiftUI

public struct SessionListView: View {
    private let store: AgentsStore
    private let isAnsweringOff: Bool
    private let open: (Session) -> Void
    private static let rowHeight: CGFloat = 46
    private static let visibleRows = 7

    public init(store: AgentsStore, isAnsweringOff: Bool, open: @escaping (Session) -> Void) {
        self.store = store
        self.isAnsweringOff = isAnsweringOff
        self.open = open
    }

    public var body: some View {
        VStack(spacing: 0) {
            list(store.rows)
            ListNotes(failures: store.failures, isAnsweringOff: isAnsweringOff)
        }
    }

    @ViewBuilder
    private func list(_ rows: [SessionRow]) -> some View {
        if rows.isEmpty {
            Text("No sessions running")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
        } else {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        SessionRowView(row: row) { open(row.session) }
                            .frame(height: Self.rowHeight)
                            .transition(.opacity)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollEdgeEffectStyle(.soft, for: .vertical)
            .frame(height: Self.rowHeight * CGFloat(min(rows.count, Self.visibleRows)))
            .padding(8)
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

/// Lights up under the pointer and gives way under a press, like a row of a system menu.
private struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Highlight(configuration: configuration) }

    private struct Highlight: View {
        let configuration: Configuration
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .background(.white.opacity(configuration.isPressed ? 0.18 : isHovered ? 0.1 : 0), in: .rect(cornerRadius: 16, style: .continuous))
                .contentShape(.rect)
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
                .animation(.easeOut(duration: 0.12), value: isHovered)
                .animation(.snappy(duration: 0.2), value: configuration.isPressed)
                .onHover { isHovered = $0 }
        }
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

    private var hubState: HubSignal.State {
        switch self {
        case .waiting: .waiting
        case .working: .working
        case .finished: .finished
        case .idle, .unknown: .quiet
        }
    }

    var symbol: String { hubState.look?.symbol ?? (self == .unknown ? "questionmark.circle" : "circle") }
    var color: Color { hubState.look?.color ?? .secondary }
}
