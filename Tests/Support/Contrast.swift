@testable import HubStyle
@testable import NotchShell
import SwiftUI

/// How well words can be read on a tile, by the formula of WCAG: 1 for not at all, 21 for black on white. Small words need 4.5.
@MainActor
public enum Contrast {
    public static let enough = 4.5

    /// At the worst place of the tile, at the lower edge of an open hub that stands over something white.
    public static func least(_ words: Color, on tint: Tint) -> Double { least(words.resolve(in: EnvironmentValues()), on: tint) }
    public static func leastQuiet(on tint: Tint) -> Double { least(QuietStyle().resolve(in: EnvironmentValues()), on: tint) }

    /// On the closed capsule over something white, without the glass, which only makes it darker.
    public static func leastOnCapsule(_ words: Color) -> Double {
        let ground = RGB(1, 1, 1) * (1 - SurfaceBackground.capsuleCover)
        return ratio(over(ground, words.resolve(in: EnvironmentValues()), 1), ground)
    }

    private typealias RGB = SIMD3<Double>

    private static func least(_ words: Color.Resolved, on tint: Tint) -> Double {
        let hub = over(RGB(1, 1, 1), SurfaceBackground.openColor.resolve(in: EnvironmentValues()), SurfaceBackground.openCover)
        let from = tint.from.resolve(in: EnvironmentValues()), to = tint.to.resolve(in: EnvironmentValues())
        return stride(from: 0.0, through: 1, by: 0.1).map { place in
            let a = tint.strength * (1 - place), b = tint.strength * 0.42 * place, both = a + b
            let light = (rgb(from) * a + rgb(to) * b) / max(both, 0.0001)
            let tile = hub * (1 - both) + light * both
            return ratio(over(tile, words, Double(words.opacity)), tile)
        }.min() ?? 1
    }

    private static func rgb(_ color: Color.Resolved) -> RGB { RGB(Double(color.red), Double(color.green), Double(color.blue)) }
    private static func over(_ below: RGB, _ color: Color.Resolved, _ opacity: Double) -> RGB { below * (1 - opacity) + rgb(color) * opacity }

    private static func ratio(_ a: RGB, _ b: RGB) -> Double {
        func light(_ color: RGB) -> Double {
            func linear(_ part: Double) -> Double { part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(color.x) + 0.7152 * linear(color.y) + 0.0722 * linear(color.z)
        }
        let (one, other) = (light(a), light(b))
        return (max(one, other) + 0.05) / (min(one, other) + 0.05)
    }
}
