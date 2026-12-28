import HubStyle
import NotchShell
import Quarantine
import SwiftUI

/// What was just moved away, for the hub to open with.
struct QuarantineCard: View {
    let store: QuarantineStore
    let copy: (String) -> Void
    @Environment(\.displayPlace) private var place

    var body: some View {
        ZStack(alignment: .top) {
            if let card = store.card {
                CardBody(thing: card.thing, store: store, copy: copy).id(card.id).transition(Motion.swap)
            }
        }
        .onChange(of: place, initial: true) { store.moved() }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { _ in store.moved() }
        .accessibilityElement(children: .contain)
    }
}

private struct CardBody: View {
    let thing: QuarantinedThing
    let store: QuarantineStore
    let copy: (String) -> Void
    /// Its end has been on the screen: before that there is no putting it back.
    @State private var isRead = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ThingTitle(thing: thing, words: "envai keeps it away from your agents").padding(12).frame(maxWidth: .infinity, alignment: .leading).onTile(.warning)
            ReadToItsEnd(isRead: $isRead) { ThingDetails(thing: thing).padding(.horizontal, 6) }
            ThingActions(thing: thing, store: store, isRead: isRead, copy: copy, leave: { store.leave(thing) })
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 16)
        .onChange(of: thing) { isRead = false } // the same one, and something about it is new
    }
}
