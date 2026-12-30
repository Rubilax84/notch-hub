import HubStyle
import SwiftUI

/// Words of a model that are meant to be read and not run: in the system font and by the system's own layout, which turns letters around that are
/// written from the right. Where plain `Text` may not show them all, as `ExactText`.
struct ProseText: View {
    /// A longer one, or one of more lines, might be taller than plain `Text` can draw.
    nonisolated static let longest = 8000, mostLines = 40

    private let text: String
    private let size: CGFloat
    private let weight: Font.Weight
    private let isQuiet: Bool

    init(_ text: String, size: CGFloat, weight: Font.Weight = .regular, isQuiet: Bool = false) {
        self.text = text
        self.size = size
        self.weight = weight
        self.isQuiet = isQuiet
    }

    var body: some View {
        if Self.isPlain(text) {
            WholeText(text)
                .font(.system(size: size, weight: weight))
                .foregroundStyle(isQuiet ? AnyShapeStyle(.quiet) : AnyShapeStyle(.primary))
        } else {
            ExactText(text, size: size - 1, isQuiet: isQuiet)
        }
    }

    /// Only of characters that every Mac has a picture of.
    nonisolated static func isPlain(_ text: String) -> Bool {
        text.utf8.count <= longest && text.utf8.count { $0 == 0x0A } < mostLines && text.unicodeScalars.allSatisfy { scalar in
            switch scalar.value {
            case 0x0A, 0x20..<0x2C00, 0x3000..<0xA000, 0xAC00..<0xD7A4, 0xFE0F, 0xFF00..<0xFFEF, 0x1F000..<0x1FB00: true
            default: false
            }
        }
    }

    /// Whether some of it is written from the right.
    nonisolated static func turnsAround(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x0590..<0x0900).contains($0.value) || (0xFB1D..<0xFE00).contains($0.value) || (0xFE70..<0xFEFF).contains($0.value) || (0x10800..<0x11000).contains($0.value) || (0x1E800..<0x1F000).contains($0.value) }
    }
}
