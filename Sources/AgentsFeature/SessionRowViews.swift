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
                Text(row.session.name).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(row.status == .idle ? AnyShapeStyle(.quiet) : AnyShapeStyle(.primary))
                HStack(spacing: 0) {
                    Text(row.isElsewhere ? row.project : row.place)
                    if row.isElsewhere, let whose = row.whose { Text(" · \(whose)").fixedSize() } // the project makes room for it
                }
                .foregroundStyle(.quiet)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 1) {
                Text(row.status.title).foregroundStyle(row.status == .waiting ? .primary : row.status.color) // there the whole tile has it
                Text([row.reason, row.time(at: now)].compactMap(\.self).joined(separator: " · ")).monospacedDigit().foregroundStyle(.quiet)
            }
            .fixedSize()
            .modifier(HidesBehindCross())
        }
    }
}

/// Takes the results of several sessions away at once: of those that are drawn beside it, and of no others.
struct ClearResultsButton: View {
    static let height: CGFloat = 24
    let title: String
    let action: () -> Void

    /// `nil` where there is no use for it.
    init?(_ rows: [SessionRow], action: @escaping () -> Void) {
        guard let title = Self.title(for: rows) else { return nil }
        (self.title, self.action) = (title, action)
    }

    /// Those that have one, of all that are drawn beside it. A question is put away by itself: it wants an answer.
    static func results(in rows: some Sequence<SessionRow>) -> [SessionRow] { rows.filter { $0.finished != nil && $0.question == nil } }

    /// By the words that stand in the rows. For one alone its cross is enough.
    static func title(for rows: [SessionRow]) -> String? {
        guard rows.count > 1 else { return nil }
        let isStopped = rows.contains { $0.status == .stopped }, isDone = rows.contains { $0.status == .finished }
        return isStopped && isDone ? "Clear Stopped and Done" : isStopped ? "Clear Stopped" : "Clear Done"
    }

    var body: some View {
        Button(title, action: action)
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
            let words = [row.session.name, row.place, row.status.title, row.reason, row.time(at: context.date)].compactMap(\.self).joined(separator: ", ")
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
        .putAwayOnHover(row.hasResult ? clear : nil, named: clearName)
    }

    @ViewBuilder private var clearAction: some View {
        if row.hasResult { Button(clearName, action: clear) }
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
