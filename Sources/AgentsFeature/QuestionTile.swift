import Core
import HubStyle
import SwiftUI

/// The question a session has ended its turn with. It is answered in the agent's own window, so the answers it offers are not shown: what cannot be
/// chosen here is only in the way.
struct QuestionTile: View {
    let row: SessionRow
    let step: NextStep
    let open: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            Badge(row.status.symbol, row.status.plate, size: 34)
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(step.question).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                    Text("\(row.session.name) · \(row.place)").font(.system(size: 11.5)).foregroundStyle(.quiet).lineLimit(1)
                }
                .fadesBeforeButton()
                .accessibilityHidden(true) // the tile says it
                if row.opens {
                    Button("Answer in \(row.session.id.source.called)", action: open)
                        .buttonStyle(PillButtonStyle())
                        .accessibilityLabel("Answer in \(row.session.id.source.called), \(row.session.name)")
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .help(row.session.path)
    }
}

extension SessionRow {
    /// For VoiceOver.
    var questionWords: String { ["\(session.name) asks", question?.step.question].compactMap(\.self).joined(separator: ", ") }
}
