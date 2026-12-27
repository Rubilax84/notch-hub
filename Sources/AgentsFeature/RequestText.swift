import Core
import HubStyle
import SwiftUI

/// Everything that will run, word for word. What does not fit scrolls, and says so.
struct RequestText: View {
    static let heightLimit: CGFloat = 216
    let parts: [PermissionRequest.Part]
    /// The last line has been on the screen.
    let onEnd: () -> Void

    @State private var position = ScrollPosition()
    @State private var hasMore = false
    @State private var offset = Offset()
    @Environment(\.colorSchemeContrast) private var contrast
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
            VStack(alignment: .leading, spacing: 10) {
                ForEach(parts.indices, id: \.self) { index in PartView(part: parts[index]) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
        .scrollPosition($position)
        .scrollBounceBehavior(.basedOnSize)
        .onScrollGeometryChange(for: Extent.self, of: Extent.init) { _, extent in
            offset.value = extent.offset
            guard let isAtEnd = extent.isAtEnd else { return }
            hasMore = !isAtEnd
            if isAtEnd { onEnd() }
        }
        .frame(maxHeight: Self.heightLimit)
        .fixedSize(horizontal: false, vertical: true) // as tall as the text, up to the limit
        .overlay(alignment: .bottom) { if hasMore { more.transition(.opacity) } }
        .animation(.easeOut(duration: 0.15), value: hasMore)
        .background(.white.opacity(0.07), in: box)
        .overlay { box.strokeBorder(.white.opacity(contrast == .increased ? 0.6 : 0.1)) }
        .clipShape(box)
    }

    private var box: RoundedRectangle { RoundedRectangle(cornerRadius: 12, style: .continuous) }

    /// Fades the text out and leads on, also for those who cannot scroll.
    private var more: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [.black.opacity(0), .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
            Button("More Below", systemImage: "chevron.down") {
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) { position.scrollTo(y: offset.value + Self.heightLimit * 0.7) }
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .padding(.bottom, 8)
            .accessibilityHint("Scrolls down. The request can be allowed when its end has been shown.")
        }
        .frame(height: 64)
    }
}

private struct PartView: View {
    let part: PermissionRequest.Part

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: part.label).font(.caption).foregroundStyle(.quiet)
            WholeText(part.text.isEmpty ? "(empty)" : part.text)
                .font(.system(.callout, design: .monospaced))
                .foregroundStyle(part.text.isEmpty ? AnyShapeStyle(.quiet) : AnyShapeStyle(.primary))
        }
        .accessibilityElement(children: .combine)
    }
}
