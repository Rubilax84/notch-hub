import Core
import HubStyle
import SwiftUI

struct ListNote: Equatable {
    let words: String
    /// Something does not work. Otherwise it only answers a click.
    var isTrouble = true
    var symbol: String { isTrouble ? "exclamationmark.triangle" : "info.circle" }
}

extension AgentsStore {
    /// What does not work, in words, and what a click did not find.
    func notes(isAnsweringOff: Bool) -> [ListNote] {
        let failing = failures.map { source, reason in
            switch reason {
            case .noAccess: "No access to some of \(source.called)’s sessions"
            case .unreadable: "\(source.called)’s sessions cannot be read"
            }
        }
        let missing = missed.map { ListNote(words: "\($0.name) has no window to open", isTrouble: false) }
        return failing.map { ListNote(words: $0) } + [missing].compactMap(\.self) + (isAnsweringOff ? [ListNote(words: "Answering could not start")] : [])
    }
}

/// Quiet lines under the sessions.
struct NoteLines: View {
    let notes: [ListNote]

    var body: some View {
        ForEach(Array(notes.enumerated()), id: \.offset) { _, note in // two may read the same
            HStack(spacing: 10) { // in line with the rows of the list
                Image(systemName: note.symbol).frame(width: 24).accessibilityHidden(true)
                Text(note.words)
            }
            .font(.system(size: 11.5))
            .foregroundStyle(.quiet)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(height: 26)
        }
    }
}
