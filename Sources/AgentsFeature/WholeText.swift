import SwiftUI

/// Text shown word for word, down to the last. Plain `Text` fails in two ways here. Where a long word does not fit a line,
/// it adds a hyphen of its own, which a command does not have. And from some hundred thousand points of height on
/// it draws nothing: a command behind thousands of empty lines would be scrolled to and not seen.
struct WholeText: View {
    /// A longer run without a space may be broken anywhere. Shorter ones always fit.
    static let longestWhole = 20

    /// So many lines are drawn as one piece.
    static let blockLines = 200

    private let blocks: [(text: String, shown: String)]
    init(_ text: String) { blocks = Self.blocks(of: text).map { ($0, Self.breakable($0)) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(blocks.indices, id: \.self) { index in
                Text(verbatim: blocks[index].shown)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(Text(verbatim: blocks[index].text))
            }
        }
    }

    /// Put together with line breaks between them, they are the text again.
    static func blocks(of text: String) -> [String] {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        return stride(from: 0, to: lines.count, by: blockLines).map { start in
            lines[start..<min(start + blockLines, lines.count)].joined(separator: "\n")
        }
    }

    /// An empty place to break at between any two characters of a long run. The line ends there without a mark.
    static func breakable(_ text: String) -> String {
        guard hasLongRun(text) else { return text }
        var result = "", run = ""
        result.reserveCapacity(text.utf8.count)
        func endRun() {
            result += run.count > longestWhole ? run.map(String.init).joined(separator: "\u{200B}") : run
            run = ""
        }
        for character in text {
            if character.isWhitespace {
                endRun()
                result.append(character)
            } else {
                run.append(character)
            }
        }
        endRun()
        return result
    }

    /// Counts bytes, of which there are never fewer than characters: most text is done with here.
    private static func hasLongRun(_ text: String) -> Bool {
        var length = 0
        for byte in text.utf8 {
            length = byte == UInt8(ascii: " ") || byte == UInt8(ascii: "\n") ? 0 : length + 1
            if length > longestWhole { return true }
        }
        return false
    }
}
