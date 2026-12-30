import SwiftUI

/// The lit surface of a tile. The hub draws it under a tile of the overview; a page puts its parts on it by `.onTile`.
public struct TileSurface: View {
    /// As the tiles of Reminders have it. What lies on a tile has the same.
    public nonisolated static let cornerRadius: CGFloat = 8
    /// The least of half a tile. Two that stand beside each other are equally tall in any case.
    public nonisolated static let halfHeight: CGFloat = 156
    /// Between two tiles.
    public nonisolated static let spacing: CGFloat = 6
    public static var shape: RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius, style: .continuous) }

    private let tint: Tint
    @Environment(\.colorSchemeContrast) private var contrast

    public init(_ tint: Tint) { self.tint = tint }

    public var body: some View {
        let isStrong = contrast == .increased
        Self.shape
            .fill(tint.gradient)
            .overlay {
                Self.shape.strokeBorder(
                    LinearGradient(colors: [.white.opacity(isStrong ? 0.7 : 0.26), .white.opacity(isStrong ? 0.4 : 0.04)], startPoint: .top, endPoint: .bottom),
                    lineWidth: isStrong ? 1 : 0.75
                )
            }
    }
}

extension View {
    /// On a tile as wide as there is room, and as tall as it needs.
    public func onTile(_ tint: Tint) -> some View {
        frame(maxWidth: .infinity, alignment: .topLeading)
            .background { TileSurface(tint) }
            .clipShape(TileSurface.shape)
    }
}
