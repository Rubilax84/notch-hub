import SwiftUI

/// A share of a whole as a ring that starts at the top.
public struct Ring: View {
    private let share: Double?
    private let colors: [Color]
    private let width: CGFloat
    private let halo: Color?

    /// Without a share only the track is drawn. The colours follow one another along the ring. With a halo it glows.
    public init(_ share: Double?, _ colors: [Color], width: CGFloat = 6, halo: Color? = nil) {
        self.share = share
        self.colors = colors
        self.width = width
        self.halo = halo
    }

    public var body: some View {
        ZStack {
            if let share, let halo {
                let arc = Circle().trim(from: 0, to: Self.length(of: share)).stroke(halo, style: StrokeStyle(lineWidth: width, lineCap: .round)).rotationEffect(.degrees(-90))
                arc.blur(radius: width * 1.2).opacity(0.9)
                arc.blur(radius: width * 0.4).opacity(0.7)
            }
            Circle().stroke(colors[0].opacity(0.2), lineWidth: width)
            if let share {
                Circle()
                    .trim(from: 0, to: Self.length(of: share))
                    .stroke(
                        AngularGradient(colors: colors + [colors[0]], center: .center, startAngle: .zero, endAngle: .degrees(360)),
                        style: StrokeStyle(lineWidth: width, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
            }
        }
        .padding(width / 2)
        .accessibilityHidden(true) // a figure always stands beside it or in it
    }

    /// Nothing at all would look like a figure that is missing.
    nonisolated static func length(of share: Double) -> Double { min(max(share, 0.012), 1) }
}

/// A share of a whole as a line.
public struct Bar: View {
    private let share: Double
    private let colors: [Color]
    @Environment(\.colorSchemeContrast) private var contrast

    public init(_ share: Double, _ colors: [Color]) {
        self.share = share
        self.colors = colors
    }

    public var body: some View {
        Capsule()
            .fill(.white.opacity(contrast == .increased ? 0.35 : 0.12))
            .overlay(alignment: .leading) {
                GeometryReader { place in
                    Capsule()
                        .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                        .frame(width: Self.length(of: share, in: place.size))
                }
            }
            .frame(height: 5)
            .accessibilityHidden(true)
    }

    /// Never shorter than it is high, or it would not be round; nothing is nothing.
    nonisolated static func length(of share: Double, in size: CGSize) -> CGFloat {
        share <= 0 ? 0 : min(max(size.height, size.width * share), size.width)
    }
}
