import HubStyle
import NotchShell
import Quarantine
import SwiftUI

/// All that is in quarantine, the latest first, and what was only told of.
struct QuarantinePage: View {
    static let tint = Tint(Palette.grey, Palette.blue, strength: 0.22)
    static let plate = [Palette.yellow, Palette.orange]

    let store: QuarantineStore
    let copy: (String) -> Void

    var body: some View {
        let things = store.shelf?.things ?? [], left = store.shelf?.left ?? []
        VStack(spacing: TileSurface.spacing) {
            ForEach(things.reversed()) { thing in
                ThingRow(thing: thing, store: store, copy: copy, isUnfolded: things.count == 1).onTile(Self.tint).transition(.opacity)
            }
            if !left.isEmpty { LeftRows(left: left).onTile(.warning).transition(.opacity) }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { _ in store.moved() }
        .task { await store.look() }
    }
}

/// A thing by its name. A click shows all of it, and only there can it be put back.
private struct ThingRow: View {
    let thing: QuarantinedThing
    let store: QuarantineStore
    let copy: (String) -> Void
    @State var isUnfolded: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(reduceMotion ? nil : Motion.change) { isUnfolded.toggle() } } label: {
                HStack(spacing: 8) {
                    ThingTitle(thing: thing, words: isUnfolded ? "In quarantine" : thing.findings.first?.says ?? "In quarantine")
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.quiet)
                        .rotationEffect(.degrees(isUnfolded ? 90 : 0))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10) // inside the button, so that its light fills the tile
            }
            .buttonStyle(RowButtonStyle())
            .accessibilityValue(isUnfolded ? "Expanded" : "Collapsed")
            if isUnfolded {
                VStack(alignment: .leading, spacing: 12) {
                    ThingDetails(thing: thing)
                    ThingActions(thing: thing, store: store, isRead: true, copy: copy)
                    // Not offered as a button: it cannot be undone and is never urgent.
                    Part("To delete it for good, in Terminal") {
                        Text(verbatim: QuarantineWords.forgetting(thing)).font(.system(size: 11.5, design: .monospaced)).textSelection(.enabled)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding([.horizontal, .bottom], 12)
                .padding(.top, 2)
                .transition(.opacity)
            }
        }
    }
}

private struct LeftRows: View {
    let left: [LeftThing]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TileHead("exclamationmark.triangle.fill", "Dangerous, left in place", Palette.yellow).accessibilityAddTraits(.isHeader)
            Text("envai found something dangerous in these and did not move them, since your agent may stop working without them. Look at them yourself.")
                .font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            ForEach(left, id: \.self) { thing in
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: thing.place).font(.system(size: 12, weight: .medium)).textSelection(.enabled)
                    Text(verbatim: thing.why).font(.system(size: 11)).foregroundStyle(.quiet)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
    }
}
