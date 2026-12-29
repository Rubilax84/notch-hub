import CodeHosts
import HubStyle
import SwiftUI

/// A request or a build in two lines with its state in words, where the heading has not said it. One with a link opens it.
struct CodeEntry: View {
    let row: CodeRow
    let hasHost: Bool
    let open: (CodeLink) -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in // the time goes on
            let words = row.spoken(withHost: hasHost, at: context.date)
            if let link = row.item.link {
                Button { open(link) } label: { line(at: context.date) }
                    .buttonStyle(RowButtonStyle())
                    .accessibilityLabel(words)
                    .accessibilityHint("Opens its page")
            } else {
                line(at: context.date)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(words)
            }
        }
        .padding(.horizontal, 4)
        .help(row.item.title) // a long one is cut
    }

    private func line(at now: Date) -> some View {
        HStack(spacing: 10) {
            row.status.badge(in: row.kind)
            VStack(alignment: .leading, spacing: 1) {
                Text(row.item.title).font(.system(size: 13.5, weight: .semibold))
                Text(row.place(withHost: hasHost)).foregroundStyle(.quiet).truncationMode(.middle)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 1) {
                if !row.kind.saysItAll { Text(row.status.state.title).foregroundStyle(row.kind.color) }
                Text(row.status.time(at: now)).monospacedDigit().foregroundStyle(.quiet)
            }
            .fixedSize()
        }
        .font(.system(size: 12, weight: .medium))
        .lineLimit(1)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .frame(height: 46)
    }
}
