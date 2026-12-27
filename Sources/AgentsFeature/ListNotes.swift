import Core
import HubStyle
import SwiftUI

extension AgentsStore {
    /// What does not work, in words.
    func notes(isAnsweringOff: Bool) -> [String] {
        failures.map { source, reason in
            switch reason {
            case .noAccess: "No access to some of \(source.name)’s sessions"
            case .unreadable: "\(source.name)’s sessions cannot be read"
            }
        } + (isAnsweringOff ? ["Answering is off"] : [])
    }
}

/// Quiet lines under the sessions.
struct NoteLines: View {
    let notes: [String]

    var body: some View {
        ForEach(notes, id: \.self) { note in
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
