import Core
import SwiftUI

/// Quiet lines under the list, for what does not work.
struct ListNotes: View {
    let notes: [String]

    init(failures: [(source: AgentSource, reason: FailureReason)], isAnsweringOff: Bool) {
        notes = failures.map { Self.words($0.source, $0.reason) } + (isAnsweringOff ? ["Answering is off"] : [])
    }

    private static func words(_ source: AgentSource, _ reason: FailureReason) -> String {
        switch reason {
        case .noAccess: "No access to some of \(source.name)’s sessions"
        case .unreadable: "\(source.name)’s sessions cannot be read"
        }
    }

    var body: some View {
        if !notes.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(notes, id: \.self) { note in
                    HStack(spacing: 10) { // in line with the rows of the list
                        Image(systemName: "exclamationmark.triangle").frame(width: 20).accessibilityHidden(true)
                        Text(note)
                    }
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.bottom, 14)
        }
    }
}
