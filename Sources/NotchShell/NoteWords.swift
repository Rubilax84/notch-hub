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

    var body: some View {
        HStack(spacing: 0) {
            leads(Text(verbatim: note.title).foregroundStyle(.white).truncationMode(.tail))
            Spacer(minLength: SurfaceLayout.gapToState)
            leads(Text(verbatim: note.state).foregroundStyle(note.color).contentTransition(.identity).fixedSize())
        }
        .lineLimit(1)
        .animation(nil, value: note) // a figure among them simply changes
    }

    private func leads(_ words: some View) -> some View {
        words
            .frame(maxHeight: .infinity, alignment: alignment)
            .contentShape(.rect)
            .onHover(perform: touch.hover)
            .onTapGesture(perform: touch.click)
    }
}
