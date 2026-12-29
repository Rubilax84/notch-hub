import SwiftUI

/// Words of a model that are meant to be read and not run: in the system font where that shows them as they are, and else as `ExactText`.
struct ProseText: View {
    /// A longer one, or one of more lines, might be taller than plain `Text` can draw.
    nonisolated static let longest = 2000, mostLines = 40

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

    /// Only of characters that stand from left to right in their order and that every Mac has a picture of.
    nonisolated static func isPlain(_ text: String) -> Bool {
        text.utf8.count <= longest && text.utf8.count { $0 == 0x0A } < mostLines && text.unicodeScalars.allSatisfy { scalar in
            switch scalar.value {
            case 0x0A, 0x20..<0x0530, 0x2010..<0x2C00, 0x3000..<0xA000, 0xAC00..<0xD7A4, 0x1F300..<0x1FB00: true
            default: false
            }
        }
    }
}
