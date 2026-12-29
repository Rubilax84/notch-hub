import Core
import HubKit
import HubStyle
import SwiftUI

/// A session in one line, for the overview.
struct SessionLine: View {
    let row: SessionRow
    let clear: () -> Void
    let action: () -> Void

    var body: some View {
        SessionButton(row: row, height: 36, clear: clear, action: action) { now in
            NameLine(row.session.name, in: row.isElsewhere ? row.project : row.place, on: row.isElsewhere ? row.whose : nil, size: 13.5)
            Spacer(minLength: 0)
            Text(row.state(at: now)).monospacedDigit().foregroundStyle(row.status.color).fixedSize().modifier(HidesBehindCross())
        }
    }
}

/// A session in two lines with its state in words, for the page.
struct SessionEntry: View {
    static let height: CGFloat = 46
    let row: SessionRow
    let clear: () -> Void
    let action: () -> Void

    var body: some View {
        SessionButton(row: row, height: Self.height, clear: clear, action: action) { now in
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
            .modifier(HidesBehindCross())
        }
    }
}

/// Takes the results of several sessions away at once: of those that are drawn beside it, and of no others.
struct ClearDoneButton: View {
    static let height: CGFloat = 24
    /// For one alone its cross is enough.
    static let least = 2
    let action: () -> Void

    var body: some View {
        Button("Clear Done", action: action)
            .buttonStyle(QuietButtonStyle())
            .padding(.trailing, 12 - QuietButtonStyle.inset) // the words end where those of the rows do
            .frame(height: Self.height)
    }
}

private struct HidesBehindCross: ViewModifier {
    @Environment(\.yieldsTrailingEdge) private var yields

    func body(content: Content) -> some View { content.opacity(yields ? 0 : 1) }
}

/// Of the cross, under the pointer and for VoiceOver.
private let clearName = "Clear"

/// What a session is behind each of its looks: a badge and a button, which VoiceOver calls by all that is known of it. One that has a result
/// to show has a cross under the pointer, which takes that away and not the session.
/// One without a window here cannot be opened, and so is no button.
private struct SessionButton<Content: View>: View {
    let row: SessionRow
    let height: CGFloat
    let clear: () -> Void
    let action: () -> Void
    @ViewBuilder let content: (_ now: Date) -> Content

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in // the time goes on
            let words = "\(row.session.name), \(row.place), \(row.status.title), \(row.time(at: context.date))"
            if !row.opens {
                line(at: context.date).accessibilityElement(children: .ignore).accessibilityLabel(words).accessibilityActions { clearAction }
            } else {
                Button(action: action) { line(at: context.date) }
                    .buttonStyle(RowButtonStyle())
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(words)
                    .accessibilityHint("Opens this session")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction(.default, action)
                    .accessibilityActions { clearAction }
            }
        }
        .padding(.horizontal, 4)
        .help(row.session.path)
        .putAwayOnHover(row.finished == nil ? nil : clear, named: clearName)
    }

    @ViewBuilder private var clearAction: some View {
        if row.finished != nil { Button(clearName, action: clear) }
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
        .fadesBeforeButton()
    }
}
