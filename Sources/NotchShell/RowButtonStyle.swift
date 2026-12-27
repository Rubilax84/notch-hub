import SwiftUI

/// A row in the open hub that does something: it lights up under the pointer and gives way when it is pressed.
public struct RowButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View { Highlight(configuration: configuration) }

    private struct Highlight: View {
        let configuration: Configuration
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .background(.white.opacity(configuration.isPressed ? 0.18 : isHovered ? 0.1 : 0), in: .rect(cornerRadius: 16, style: .continuous))
                .contentShape(.rect)
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
                .animation(.easeOut(duration: 0.12), value: isHovered)
                .animation(.snappy(duration: 0.2), value: configuration.isPressed)
                .onHover { isHovered = $0 }
        }
    }
}
