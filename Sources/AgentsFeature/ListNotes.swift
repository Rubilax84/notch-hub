import Core
import HubStyle
import SwiftUI

extension AgentsStore {
    /// What does not work, in words, and what a click did not find.
    func notes(isAnsweringOff: Bool) -> [String] {
        failures.map { source, reason in
            switch reason {
            case .noAccess: "No access to some of \(source.called)’s sessions"
            case .unreadable: "\(source.called)’s sessions cannot be read"
            }
        } + (missed.map { ["\($0.name) has no window to open"] } ?? []) + (isAnsweringOff ? ["Answering could not start"] : [])
    }
}

/// Quiet lines under the sessions.
struct NoteLines: View {
    let notes: [String]

    var body: some View {
        ForEach(Array(notes.enumerated()), id: \.offset) { _, note in // two may read the same
            HStack(spacing: 10) { // in line with the rows of the list
                Image(systemName: "exclamationmark.triangle").frame(width: 24).accessibilityHidden(true)
                Text(note)
            }
            .font(.system(size: 11.5))
            .foregroundStyle(.quiet)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(height: 26)
        }
    }
}
