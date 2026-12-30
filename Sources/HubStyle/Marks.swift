import SwiftUI

/// A white symbol on a small coloured plate: what a row is about. Its upper edge catches the light, as that of the tile it lies on does.
public struct Badge: View {
    private let symbol: String
    private let colors: [Color]
    private let size: CGFloat

    public init(_ symbol: String, _ colors: [Color], size: CGFloat = 24) {
        self.symbol = symbol
        self.colors = colors
        self.size = size
    }

    public var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.5, weight: .bold))
            .foregroundStyle(.white)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: size, height: size)
            .background(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom), in: plate)
            .overlay { plate.strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .clear], startPoint: .top, endPoint: .center), lineWidth: 0.75) }
            .accessibilityHidden(true) // the words beside it say the same
    }

    private var plate: RoundedRectangle { RoundedRectangle(cornerRadius: size * 0.3, style: .continuous) }
}

/// How a tile names itself.
public struct TileHead: View {
    private let symbol: String
    private let title: String
    private let color: Color

    public init(_ symbol: String, _ title: String, _ color: Color) {
        self.symbol = symbol
        self.title = title
        self.color = color
    }

    public var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).contentTransition(.symbolEffect(.replace)).accessibilityHidden(true)
            Text(title)
        }
        .font(.system(size: 12, weight: .bold))
        .foregroundStyle(color)
        .lineLimit(1)
    }
}

/// One figure with its symbol, in a small capsule.
public struct Pill: View {
    private let symbol: String
    private let text: String
    private let color: Color

    public init(_ symbol: String, _ text: String, _ color: Color) {
        self.symbol = symbol
        self.text = text
        self.color = color
    }

    public var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).foregroundStyle(color).accessibilityHidden(true)
            Text(text).figure()
        }
        .font(.system(size: 11, weight: .semibold, design: .rounded))
        .padding(.horizontal, 7)
        .frame(height: 21)
        .background(color.opacity(0.17), in: .capsule)
        .fixedSize()
    }
}
