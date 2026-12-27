import Core
import HubStyle
import SwiftUI

/// A session in one line, for the overview.
struct SessionLine: View {
    let row: SessionRow
    let action: () -> Void

    var body: some View {
        SessionButton(row: row, height: 36, action: action) { now in
            NameLine(row.session.name, in: row.project, size: 13.5)
            Spacer(minLength: 0)
            Text(row.state(at: now)).monospacedDigit().foregroundStyle(row.status.color).fixedSize()
        }
    }
}

/// A session in two lines with its state in words, for the page.
struct SessionEntry: View {
    static let height: CGFloat = 46
    let row: SessionRow
    let action: () -> Void

    var body: some View {
        SessionButton(row: row, height: Self.height, action: action) { now in
            VStack(alignment: .leading, spacing: 1) {
                Text(row.session.name).font(.system(size: 13.5, weight: .semibold))
                Text(row.project).foregroundStyle(.quiet)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 1) {
                Text(row.status.title)
                Text(row.time(at: now)).monospacedDigit().foregroundStyle(.quiet)
            }
            .fixedSize()
        }
    }
}

/// What a session is behind each of its looks: a badge and a button, which VoiceOver calls by all that is known of it.
private struct SessionButton<Content: View>: View {
    let row: SessionRow
    let height: CGFloat
    let action: () -> Void
    @ViewBuilder let content: (_ now: Date) -> Content

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in // the time goes on
            Button(action: action) {
                HStack(spacing: 10) {
                    Badge(row.status.symbol, row.status.plate)
                    content(context.date)
                }
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity)
                .frame(height: height)
            }
            .buttonStyle(RowButtonStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(row.session.name), \(row.project), \(row.status.title), \(row.time(at: context.date))")
            .accessibilityHint("Opens this session")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, action)
        }
        .padding(.horizontal, 4)
        .help(row.session.folder.path(percentEncoded: false))
    }
}
