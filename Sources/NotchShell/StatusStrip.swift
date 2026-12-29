import SwiftUI

/// What the closed notch has to say below the camera: words, and how far something is.
struct StatusStrip: View {
    let glance: Glance
    let touch: WordsTouch
    /// The corner of the notch takes the ends.
    private static let margin: CGFloat = 12

    var body: some View {
        VStack(spacing: 0) {
            if let note = glance.telling {
                NoteWords(note: note, touch: touch)
                    .font(.system(size: 12, weight: .semibold))
                    .frame(height: SurfaceLayout.noteHeight)
                    .id(note.id)
                    .transition(Motion.compact)
            }
            if let progress = glance.progress {
                line(progress).frame(height: SurfaceLayout.lineHeight, alignment: .top)
            }
        }
        .padding(.horizontal, Self.margin)
    }

    private func line(_ progress: Glance.Progress) -> some View {
        GeometryReader { place in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.2))
                Capsule().fill(progress.color).frame(width: min(max(place.size.width * progress.share, 3), place.size.width))
            }
            .animation(nil, value: progress) // as every figure of the hub, it simply stands there
        }
        .frame(height: 3)
    }
}
