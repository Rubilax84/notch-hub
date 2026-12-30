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

/// A quiet cross that takes something away.
public struct CrossButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.quiet)
            .frame(width: 24, height: 28)
            .lightsUp(cornerRadius: 6, isPressed: configuration.isPressed)
    }
}

/// Words that do something, as quiet as those they stand beside.
public struct QuietButtonStyle: ButtonStyle {
    /// Between the words and the edge of the light: whoever has them in line with others takes it off.
    public static let inset: CGFloat = 8
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11.5))
            .foregroundStyle(.quiet)
            .padding(.horizontal, Self.inset)
            .frame(height: 20)
            .lightsUp(cornerRadius: 6, isPressed: configuration.isPressed)
            .fixedSize()
    }
}

/// A button as wide as its place, for words that may take several lines. While it cannot be pressed it lies flat, and its words are
/// as clear as ever: they may have to be read first.
public struct WideButtonStyle: ButtonStyle {
    private let color: Color?
    /// `color` is what the button says of itself. It has the usual grey without one.
    public init(_ color: Color? = nil) { self.color = color }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(ButtonSurface(shape: TileSurface.shape, isPressed: configuration.isPressed, color: color))
    }
}

/// Lighter than what lies around it, and lighter still under the pointer and under a press.
struct ButtonSurface<S: InsettableShape>: ViewModifier {
    nonisolated static var rest: Double { 0.2 }
    /// A colour is darker than white, and takes more to be as light. More than under a press, and words were hard to read on it.
    nonisolated static var colored: [Double] { [0.24, 0.29, 0.34] }

    let shape: S
    let isPressed: Bool
    var color: Color?
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content
            .background(light, in: shape)
            .overlay { shape.strokeBorder(edge, lineWidth: contrast == .increased ? 1 : 0.75) }
            .contentShape(shape)
            .animation(.easeOut(duration: 0.12), value: isHovered)
            .onHover { isHovered = $0 }
    }

    /// It catches the light from above, as the tiles do.
    private var edge: LinearGradient {
        LinearGradient(colors: contrast == .increased ? [.white.opacity(0.7)] : [.white.opacity(0.26), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom)
    }

    private var light: Color {
        guard isEnabled else { return (color ?? .white).opacity(color == nil ? 0.07 : 0.14) }
        let steps = color == nil ? [Self.rest, 0.28, 0.36] : Self.colored
        return (color ?? .white).opacity(steps[isPressed ? 2 : isHovered ? 1 : 0])
    }
}
