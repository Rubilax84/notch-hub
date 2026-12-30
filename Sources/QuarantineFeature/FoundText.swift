import HubStyle
import SwiftUI

/// What was found in a file, and where: word for word, for it is what a "yes" is to. Plain `Text` would turn letters around that are written from the
/// right, `cp א > ב` with its source and its target. Where there can be none it is plain, and can be copied.
struct FoundText: View {
    private let text: String
    private let size: CGFloat
    private let isQuiet: Bool
    private let design: Font.Design

    init(_ text: String, size: CGFloat = 11.5, design: Font.Design = .monospaced, isQuiet: Bool = false) {
        (self.text, self.size, self.design, self.isQuiet) = (text, size, design, isQuiet)
    }

    var body: some View {
        if Self.isPlain(text) {
            Text(verbatim: text).font(.system(size: size, design: design)).foregroundStyle(isQuiet ? AnyShapeStyle(.quiet) : AnyShapeStyle(.primary))
        } else {
            ExactText(text, size: size, isQuiet: isQuiet)
        }
    }

    static func isPlain(_ text: String) -> Bool { text.utf8.allSatisfy { $0 < 0x80 } }
}
