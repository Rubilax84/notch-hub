import SwiftUI

/// The colours of the hub. Each is bright enough for words on a tile of any `Tint` below; `HubStyleTests` measures it.
public enum Palette {
    public static let orange = Color(hex: 0xFF9F2E), coral = Color(hex: 0xFF7A59), yellow = Color(hex: 0xFFD426), red = Color(hex: 0xFF4B4B)
    public static let green = Color(hex: 0x32D974), mint = Color(hex: 0x4FE3C1), cyan = Color(hex: 0x5AD7FF), blue = Color(hex: 0x2F8CFF)
    public static let purple = Color(hex: 0xB47BFF), pink = Color(hex: 0xFF5FA8), lilac = Color(hex: 0xCFA8FF), grey = Color(hex: 0x9AA3B2)
    /// Lighter ones of a colour that is too dark for small words.
    public static let rose = Color(hex: 0xFF8F8F), sky = Color(hex: 0x8CC4FF)
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

/// The light on a tile: from one colour at its upper left to another at its lower right.
public struct Tint: Equatable, Sendable {
    public var from: Color
    public var to: Color
    /// 0 to 1: how much of the first colour is seen. Beyond `strongest` words are hard to read.
    public var strength: Double

    public static let strongest = 0.42

    public init(_ from: Color, _ to: Color, strength: Double = 0.3) {
        self.from = from
        self.to = to
        self.strength = min(max(strength, 0), Self.strongest)
    }

    /// Something waits for the user.
    public static let waiting = Tint(Palette.orange, Palette.coral, strength: 0.42)
    /// Something is about to go wrong.
    public static let warning = Tint(Palette.yellow, Palette.orange, strength: 0.3)
    /// Something went wrong, or it is too late.
    public static let failure = Tint(Palette.red, Palette.pink, strength: 0.34)

    var gradient: LinearGradient {
        LinearGradient(colors: [from.opacity(strength), to.opacity(strength * 0.42)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Words that stand behind others. Not `.secondary`: that is too faint on a coloured tile.
public struct QuietStyle: ShapeStyle {
    static let opacity = 0.75
    static let contrastOpacity = 0.92

    public func resolve(in environment: EnvironmentValues) -> Color {
        .white.opacity(environment.colorSchemeContrast == .increased ? Self.contrastOpacity : Self.opacity)
    }
}

extension ShapeStyle where Self == QuietStyle {
    public static var quiet: QuietStyle { QuietStyle() }
}
