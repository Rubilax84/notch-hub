import SwiftUI

/// What the words of the closed surface do under the pointer.
struct WordsTouch {
    let hover: (Bool) -> Void
    let click: () -> Void
}

/// What something is about at one end and its state at the other. Both lead to that very thing; what lies between them belongs to the surface.
struct NoteWords: View {
    let note: Glance.Note
    let touch: WordsTouch
    var alignment = Alignment.top
    @State private var isPointedAt = false

    var body: some View {
        HStack(spacing: 0) {
            leads(Text(verbatim: note.title).underline(isPointedAt).foregroundStyle(.white).truncationMode(.tail))
            Spacer(minLength: SurfaceLayout.gapToState)
            leads(Text(verbatim: note.state).foregroundStyle(note.color).contentTransition(.identity).fixedSize()).layoutPriority(1)
        }
        .lineLimit(1)
        .animation(nil, value: note) // a figure among them simply changes
    }

    private func leads(_ words: some View) -> some View {
        words
            .frame(maxHeight: .infinity, alignment: alignment)
            .contentShape(.rect)
            .onHover {
                isPointedAt = $0
                touch.hover($0)
            }
            .onTapGesture(perform: touch.click)
    }
}
