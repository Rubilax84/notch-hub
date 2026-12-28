import SwiftUI

/// What the closed notch has to say below the camera: words, how far something is, or both.
struct StatusStrip: View {
    let glance: Glance
    /// The corner of the notch takes the ends.
    private static let margin: CGFloat = 11

    var body: some View {
        VStack(spacing: 0) {
            if let note = glance.note {
                HStack(spacing: 8) {
                    Text(verbatim: note.title).layoutPriority(1)
                    Spacer(minLength: 0)
                    if let detail = note.detail { Text(verbatim: detail).opacity(0.7) }
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(1)
                .frame(height: SurfaceLayout.noteHeight, alignment: .top)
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
