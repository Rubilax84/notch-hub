import Core
import HubStyle
import SwiftUI

/// A session in one line, for the overview.
struct SessionLine: View {
    let row: SessionRow
    let action: () -> Void

    var body: some View {
        SessionButton(row: row, height: 36, action: action) { now in
            NameLine(row.session.name, in: row.isElsewhere ? row.project : row.place, on: row.isElsewhere ? row.whose : nil, size: 13.5)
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
                HStack(spacing: 0) {
                    Text(row.isElsewhere ? row.project : row.place)
                    if row.isElsewhere, let whose = row.whose { Text(" · \(whose)").fixedSize() } // the project makes room for it
                }
                .foregroundStyle(.quiet)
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
/// One on another computer cannot be opened from here, and so is no button.
private struct SessionButton<Content: View>: View {
    let row: SessionRow
    let height: CGFloat
    let action: () -> Void
    @ViewBuilder let content: (_ now: Date) -> Content

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in // the time goes on
            let words = "\(row.session.name), \(row.place), \(row.status.title), \(row.time(at: context.date))"
            if row.isElsewhere {
                line(at: context.date).accessibilityElement(children: .ignore).accessibilityLabel(words)
            } else {
                Button(action: action) { line(at: context.date) }
                    .buttonStyle(RowButtonStyle())
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(words)
                    .accessibilityHint("Opens this session")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction(.default, action)
            }
        }
        .padding(.horizontal, 4)
        .help(row.session.path)
    }

    private func line(at now: Date) -> some View {
        HStack(spacing: 10) {
            Badge(row.status.symbol, row.status.plate)
            content(now)
        }
        .font(.system(size: 12, weight: .medium))
        .lineLimit(1)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .frame(height: height)
    }
}
