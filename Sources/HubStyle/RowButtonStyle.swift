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

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .bold))
            .padding(.horizontal, 13)
            .frame(height: 27)
            .modifier(ButtonSurface(shape: .capsule, isPressed: configuration.isPressed))
            .fixedSize()
    }
}

/// A button as wide as its place, for words that may take several lines. While it cannot be pressed it lies flat, and its words are
/// as clear as ever: they may have to be read first.
public struct WideButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(ButtonSurface(shape: TileSurface.shape, isPressed: configuration.isPressed))
    }
}

/// Lighter than what lies around it, and lighter still under the pointer and under a press.
struct ButtonSurface<S: InsettableShape>: ViewModifier {
    nonisolated static var rest: Double { 0.2 }

    let shape: S
    let isPressed: Bool
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content
            .background(.white.opacity(!isEnabled ? 0.07 : isPressed ? 0.36 : isHovered ? 0.28 : Self.rest), in: shape)
            .overlay { if contrast == .increased { shape.strokeBorder(.white.opacity(0.7)) } }
            .contentShape(shape)
            .animation(.easeOut(duration: 0.12), value: isHovered)
            .onHover { isHovered = $0 }
    }
}
