import SwiftUI

/// A title shown word for word. Where a long word does not fit a line, plain `Text` adds a hyphen of its own,
/// which the name of a tool does not have. For what is going to run there is `ExactText`.
struct WholeText: View {
    /// A longer run without a space may be broken anywhere. Shorter ones always fit.
    static let longestWhole = 20

    private let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(verbatim: Self.breakable(text))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(Text(verbatim: text))
    }

    /// An empty place to break at between any two characters of a long run. The line ends there without a mark.
    static func breakable(_ text: String) -> String {
        text.split(separator: " ", omittingEmptySubsequences: false)
            .map { $0.count > longestWhole ? $0.map(String.init).joined(separator: "\u{200B}") : String($0) }
            .joined(separator: " ")
    }
}
