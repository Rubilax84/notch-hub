import SwiftUI

/// Something long, scrolled where it is longer than a card can be. Tells when its end has been on the screen.
struct ReadToItsEnd<Content: View>: View {
    /// Room for a few findings.
    private static var tallest: CGFloat { 300 }

    @Binding var isRead: Bool
    @ViewBuilder let content: Content
    @State private var height: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                content
                Color.clear.frame(height: 1).onScrollVisibilityChange { if $0 { isRead = true } }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .frame(height: min(height, Self.tallest))
        .scrollBounceBehavior(.basedOnSize)
    }
}
