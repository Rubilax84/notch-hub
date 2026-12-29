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
        if let putAway = tile.putAway {
            tile.content(dismiss)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .fadesBeforeButton()
                .putAwayOnHover(putAway)
        } else {
            tile.content(dismiss)
        }
    }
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
