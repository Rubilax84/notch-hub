import SwiftUI

/// A row in the open hub that does something: it lights up under the pointer and gives way when it is pressed.
public struct RowButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration) }

    private struct Row: View {
        let configuration: Configuration
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            configuration.label
                .lightsUp(cornerRadius: TileSurface.cornerRadius, isPressed: configuration.isPressed)
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
                .animation(.snappy(duration: 0.2), value: configuration.isPressed)
        }
    }
}

extension View {
    /// Tells that a click here does something: a light under the pointer, and a stronger one under a press.
    public func lightsUp(cornerRadius: CGFloat, isPressed: Bool = false) -> some View {
        modifier(PointerLight(cornerRadius: cornerRadius, isPressed: isPressed))
    }
}

private struct PointerLight: ViewModifier {
    let cornerRadius: CGFloat
    let isPressed: Bool
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .background(.white.opacity(isPressed ? 0.18 : isHovered ? 0.1 : 0), in: .rect(cornerRadius: cornerRadius, style: .continuous))
            .contentShape(.rect)
            .animation(.easeOut(duration: 0.12), value: isHovered)
            .onHover { isHovered = $0 }
    }
}

/// A small button on a tile, "Open".
public struct PillButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View { Highlight(configuration: configuration) }

    private struct Highlight: View {
        let configuration: Configuration
        @State private var isHovered = false
        @Environment(\.colorSchemeContrast) private var contrast

        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 13)
                .frame(height: 27)
                .background(.white.opacity(configuration.isPressed ? 0.36 : isHovered ? 0.28 : 0.2), in: .capsule)
                .overlay { if contrast == .increased { Capsule().strokeBorder(.white.opacity(0.7)) } }
                .contentShape(.capsule)
                .fixedSize()
                .animation(.easeOut(duration: 0.12), value: isHovered)
                .onHover { isHovered = $0 }
        }
    }
}
