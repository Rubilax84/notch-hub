import HubKit
import HubStyle
import SwiftUI

extension ModuleTile {
    static func link(_ offer: LinkOffer, _ store: LinkStore, refuse: @escaping () -> Void) -> ModuleTile {
        ModuleTile(id: "link", width: .full, tint: offer.tint, opensPage: true, label: { "\(offer.title), \(offer.detail)" }) { _ in
            HStack(spacing: 10) {
                OfferTitle(offer: offer).accessibilityHidden(true) // the tile says it
                Spacer(minLength: 0)
                switch offer.state {
                case .open, .failed:
                    Button(offer.consent) { store.accept() }.buttonStyle(PillButtonStyle())
                    if offer.canRefuse {
                        Button("Don’t Offer \(offer.agent) Again", systemImage: "xmark", action: refuse)
                            .labelStyle(.iconOnly)
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.quiet)
                            .frame(width: 20, height: 28)
                            .contentShape(.rect)
                            .help("Don’t offer this again")
                    }
                case .working: ProgressView().controlSize(.small).accessibilityHidden(true)
                case .done: EmptyView()
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 50)
        }
    }
}

/// What it is good for and what it changes, before somebody says yes.
struct LinkPage: View {
    let offer: LinkOffer
    let store: LinkStore
    let refuse: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            OfferTitle(offer: offer).accessibilityElement(children: .combine)
            Text("When \(offer.agent) asks for permission, the notch opens with the request, and you allow or deny it there. Nothing is ever allowed by itself.")
            Text("This \(offer.isUpdate ? "puts the newest" : "adds the") Notch Hub connection \(offer.isUpdate ? "into" : "to") \(offer.agent)’s settings. \(offer.words.note) You can turn it off in Settings, under Sessions.")
                .foregroundStyle(.quiet)
            if offer.canAccept {
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    if offer.canRefuse { Button("Don’t Offer Again", action: refuse) }
                    Button(offer.consent) { store.accept() }
                }
                .buttonStyle(.glass)
                .controlSize(.large)
            }
        }
        .font(.system(size: 12.5))
        .fixedSize(horizontal: false, vertical: true)
        .padding(12)
        .onTile(offer.tint)
    }
}

private struct OfferTitle: View {
    let offer: LinkOffer

    var body: some View {
        HStack(spacing: 10) {
            Badge(offer.state == .done ? "checkmark" : LinkLook.symbol, offer.state == .done ? [Palette.green, Palette.mint] : [Palette.blue, Palette.cyan], size: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: offer.title).font(.system(size: 13, weight: .semibold))
                Text(verbatim: offer.detail).font(.system(size: 11)).foregroundStyle(.quiet)
            }
            .lineLimit(1)
        }
    }
}

private extension LinkOffer {
    var tint: Tint {
        switch state {
        case .open, .working: LinkLook.tint
        case .failed: .warning
        case .done: LinkLook.done
        }
    }
}
