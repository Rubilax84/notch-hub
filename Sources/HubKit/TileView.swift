import HubStyle
import SwiftUI

/// A tile on its surface. One that opens a page takes a click anywhere, but not where a button of its own stands.
struct TileView: View {
    let tile: ModuleTile
    let open: (() -> Void)?
    let dismiss: () -> Void

    var body: some View {
        if let open {
            // Not a `Button`: that would be one element for VoiceOver and swallow the buttons in it. The gesture leaves them their clicks.
            // So the tile is a group: a button for the whole of it, and those.
            surface
                .lightsUp(cornerRadius: TileSurface.cornerRadius)
                .onTapGesture(perform: open)
                .background { SpokenButton(label: tile.label, action: open, putAway: tile.putAway) }
                .accessibilityElement(children: .contain)
        } else {
            surface
        }
    }

    private var surface: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background { TileSurface(tile.tint) }
            .clipShape(TileSurface.shape)
    }

    @ViewBuilder private var content: some View {
        if let putAway = tile.putAway { tile.content(dismiss).modifier(PutAwayOnHover(putAway: putAway)) } else { tile.content(dismiss) }
    }
}

/// The button is over the tile while the pointer is. Nothing moves aside for it.
private struct PutAwayOnHover: ViewModifier {
    let putAway: () -> Void
    @State private var isHovered = false
    /// Pictures have no pointer.
    @Environment(\.showsTileButtons) private var showsButtons

    func body(content: Content) -> some View {
        let isShown = isHovered || showsButtons
        content
            .environment(\.yieldsTrailingEdge, isShown)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .mask { opening(isShown) }
            .overlay(alignment: .trailing) { if isShown { PutAwayButton(action: putAway) } }
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
            .animation(.easeOut(duration: 0.12), value: isHovered)
    }

    /// Words that reach as far as the button fade out before it.
    private func opening(_ isShown: Bool) -> some View {
        HStack(spacing: 0) {
            Rectangle()
            LinearGradient(colors: [.black, .black.opacity(isShown ? 0 : 1)], startPoint: .leading, endPoint: .trailing).frame(width: 16)
            Rectangle().opacity(isShown ? 0 : 1).frame(width: 32)
        }
    }
}

/// "I have seen it", as macOS has it on a notification: there while the pointer is over the tile. For VoiceOver it is an action of the tile.
private struct PutAwayButton: View {
    static let name = "Mark as Seen"
    let action: () -> Void

    var body: some View {
        Button(Self.name, systemImage: "xmark", action: action)
            .buttonStyle(CrossButtonStyle())
            .help(Self.name)
            .padding(.trailing, 8)
            .frame(maxHeight: .infinity)
            .accessibilityHidden(true)
            .transition(.opacity)
    }
}

extension EnvironmentValues {
    /// Whether the buttons that wait for the pointer are there without it.
    @Entry var showsTileButtons = false
    /// A button of the hub is over the trailing edge of the tile: what the tile has there gives way, so that it is not cut.
    @Entry public var yieldsTrailingEdge = false
}

/// The whole tile for VoiceOver. A view of its own: what its words are made of may change every second, and the tile need not be made anew.
private struct SpokenButton: View {
    let label: () -> String
    let action: () -> Void
    let putAway: (() -> Void)?

    var body: some View {
        Color.clear
            .accessibilityElement()
            .accessibilityLabel(label())
            .accessibilityHint("Shows more")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, action)
            .accessibilityActions { if let putAway { Button(PutAwayButton.name, action: putAway) } }
            .accessibilitySortPriority(1)
    }
}
