import HubStyle
import SwiftUI

/// What has to be read before a yes, as tall as it is up to a limit. What does not fit scrolls, and says so.
struct ReadingBox<Content: View>: View {
    let heightLimit: CGFloat
    /// Whether its edge is drawn, or only that of what lies in it.
    var isFramed = true
    /// What reading it to its end is good for.
    let hint: String
    /// The last line has been on the screen.
    let onEnd: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var position = ScrollPosition()
    @State private var hasMore = false
    @State private var offset = Offset()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Changes with every step of scrolling, and nothing is drawn by it.
    private final class Offset { var value: CGFloat = 0 }

    private struct Extent: Equatable {
        var offset: CGFloat
        /// `nil` until there is something to see.
        var isAtEnd: Bool?

        init(_ geometry: ScrollGeometry) {
            offset = geometry.contentOffset.y
            let isLaidOut = geometry.contentSize.height > 0 && geometry.containerSize.height > 0
            isAtEnd = isLaidOut ? geometry.visibleRect.maxY >= geometry.contentSize.height - 1 : nil
        }
    }

    var body: some View {
        ScrollView {
            content()
        }
        .scrollPosition($position)
        .scrollBounceBehavior(.basedOnSize)
        .onScrollGeometryChange(for: Extent.self, of: Extent.init) { _, extent in
            offset.value = extent.offset
            guard let isAtEnd = extent.isAtEnd else { return }
            hasMore = !isAtEnd
            if isAtEnd { onEnd() }
        }
        .frame(maxHeight: heightLimit)
        .fixedSize(horizontal: false, vertical: true) // as tall as the text, up to the limit
        .overlay(alignment: .bottom) { if hasMore { more.transition(.opacity) } }
        .animation(.easeOut(duration: 0.15), value: hasMore)
        .sheet(isDrawn: isFramed)
        .clipShape(TileSurface.shape)
    }

    /// Fades the text out and leads on, also for those who cannot scroll.
    private var more: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [.black.opacity(0), .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
            Button("More Below", systemImage: "chevron.down") {
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) { position.scrollTo(y: offset.value + heightLimit * 0.7) }
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .padding(.bottom, 8)
            .accessibilityHint("Scrolls down. \(hint)")
        }
        .frame(height: 64)
    }
}

extension View {
    /// The quiet surface that lies on a card, with a clear edge where more contrast is asked for.
    func sheet(isDrawn: Bool = true, isMarked: Bool = false, _ tone: Color? = nil) -> some View { modifier(QuietSheet(isDrawn: isDrawn, isMarked: isMarked, tone: tone)) }
}

private struct QuietSheet: ViewModifier {
    let isDrawn: Bool
    let isMarked: Bool
    /// Its own colour, which it keeps when it is chosen: that is told by the edge and the mark.
    let tone: Color?
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content
            .background(ground, in: TileSurface.shape)
            .overlay { if isDrawn { TileSurface.shape.strokeBorder(edge) } }
    }

    private var ground: Color {
        if let tone { return tone.opacity(0.2) }
        return isMarked ? Palette.orange.opacity(0.2) : .white.opacity(isDrawn ? 0.07 : 0)
    }

    private var edge: Color {
        let isStrong = contrast == .increased
        return isMarked ? Palette.orange.opacity(isStrong ? 1 : 0.7) : .white.opacity(isStrong ? 0.6 : 0.1)
    }
}
