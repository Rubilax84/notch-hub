import HubStyle
import SwiftUI

extension View {
    /// Gives a tile, or a row of one, a cross while the pointer is over it. Nothing moves aside for it: what reaches as far as the cross has
    /// `fadesBeforeButton`, or hides while `yieldsTrailingEdge` is true. VoiceOver does not find the cross: whoever has it gives it the action.
    /// `nil` while there is nothing to put away.
    public func putAwayOnHover(_ putAway: (() -> Void)?, named name: String? = nil) -> some View { modifier(PutAwayOnHover(putAway: putAway, name: name ?? PutAwayButton.name)) }

    /// Words that reach as far as a button of the hub fade out before it.
    public func fadesBeforeButton() -> some View { modifier(FadeBeforeButton()) }
}

extension EnvironmentValues {
    /// Whether the buttons that wait for the pointer are there without it.
    @Entry var showsTileButtons = false
    /// A button of the hub is over the trailing edge of the tile or the row: what stands there gives way, so that it is not cut.
    @Entry public var yieldsTrailingEdge = false
}

private struct PutAwayOnHover: ViewModifier {
    let putAway: (() -> Void)?
    let name: String
    @State private var isHovered = false
    /// Pictures have no pointer.
    @Environment(\.showsTileButtons) private var showsButtons

    func body(content: Content) -> some View {
        let isShown = putAway != nil && (isHovered || showsButtons)
        content
            .environment(\.yieldsTrailingEdge, isShown)
            .overlay(alignment: .trailing) { if isShown, let putAway { PutAwayButton(name: name, action: putAway) } }
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
            .animation(.easeOut(duration: 0.12), value: isShown)
    }
}

private struct FadeBeforeButton: ViewModifier {
    @Environment(\.yieldsTrailingEdge) private var yields

    func body(content: Content) -> some View {
        content.mask {
            HStack(spacing: 0) {
                Rectangle()
                LinearGradient(colors: [.black, .black.opacity(yields ? 0 : 1)], startPoint: .leading, endPoint: .trailing).frame(width: 16)
                Rectangle().opacity(yields ? 0 : 1).frame(width: 32)
            }
        }
    }
}

/// "I have seen it", as macOS has it on a notification: there while the pointer is over what it takes away.
struct PutAwayButton: View {
    static let name = "Mark as Seen"
    let name: String
    let action: () -> Void

    var body: some View {
        Button(name, systemImage: "xmark", action: action)
            .buttonStyle(CrossButtonStyle())
            .help(name)
            .padding(.trailing, 8)
            .frame(maxHeight: .infinity)
            .accessibilityHidden(true)
            .transition(.opacity)
    }
}
