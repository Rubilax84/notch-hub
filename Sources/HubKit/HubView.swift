import HubStyle
import NotchShell
import SwiftUI

/// What the open hub shows: the page that wants attention, the page of a module, or the tiles of all.
public struct HubView: View {
    private let hub: ModuleHub
    private let page: HubPage
    private let dismiss: () -> Void
    @Environment(\.hubVisit) private var visit

    public init(hub: ModuleHub, page: HubPage, dismiss: @escaping () -> Void) {
        self.hub = hub
        self.page = page
        self.dismiss = dismiss
    }

    public var body: some View {
        switch page {
        case .overview:
            let open = hub.page(in: visit)
            ZStack(alignment: .top) {
                if let open, let content = open.section?.page {
                    Scrolling { content(dismiss) }.id(open.instance).transition(Motion.swap)
                } else {
                    Overview(tiles: hub.tiles, open: { hub.open($0, in: visit) }, dismiss: dismiss).transition(Motion.swap)
                }
            }
            .modifier(PageTitle(module: open, back: { hub.goBack(in: visit) }))
        case .attention:
            if let module = hub.attending, let attention = module.attention {
                attention.content(dismiss).id(module.instance)
            }
        }
    }
}

/// The overview has the title of the hub.
private struct PageTitle: ViewModifier {
    let module: HubModule?
    let back: @MainActor () -> Void

    func body(content: Content) -> some View {
        content
            .hubTitle(module?.name, back: back)
            .accessibilityAction(.escape) { if module != nil { back() } }
    }
}

enum HubLayout {
    /// Between the edge of the hub and its tiles.
    static let margin: CGFloat = 12
}

/// As tall as what is in it, up to what the display has room for.
private struct Scrolling<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.contentHeightLimit) private var heightLimit
    @State private var position = ScrollPosition(edge: .top)

    var body: some View {
        ScrollView {
            content
                .padding(.horizontal, HubLayout.margin)
                .padding(.top, 6)
                .padding(.bottom, HubLayout.margin)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollPosition($position)
        .scrollEdgeEffectStyle(.soft, for: .vertical)
        .frame(maxHeight: heightLimit)
        .fixedSize(horizontal: false, vertical: true)
        .task { // the spring of the opening goes beyond its end for a moment, and leaves a long list two points below its beginning
            try? await Task.sleep(for: Motion.settled)
            if !position.isPositionedByUser { position.scrollTo(edge: .top) }
        }
    }
}

/// The hub with nothing in it. Whoever opens it for the first time learns what it is for.
private struct Quiet: View {
    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: "moon.stars.fill").font(.system(size: 20)).symbolRenderingMode(.monochrome).foregroundStyle(Palette.grey).padding(.bottom, 5).accessibilityHidden(true)
            Text("Nothing is going on").font(.system(size: 13.5, weight: .semibold))
            Text("What your agents, builds and programs do shows here.").font(.system(size: 11.5)).foregroundStyle(.quiet)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 14)
        .padding(.bottom, 22)
        .accessibilityElement(children: .combine)
    }
}

private struct Overview: View {
    let tiles: [HubTile]
    let open: (HubModule) -> Void
    let dismiss: () -> Void

    /// `nil` where nothing stands below the alerts, or there are none.
    private var lastAlert: HubTile.ID? { tiles.last?.alarm == nil ? tiles.last { $0.alarm != nil }?.id : nil }

    var body: some View {
        if tiles.isEmpty {
            Quiet()
        } else {
            Scrolling {
                TileGrid {
                    ForEach(tiles) { tile in
                        TileView(tile: tile.tile, open: tile.opensPage ? { open(tile.module) } : nil, dismiss: dismiss)
                            .layoutValue(key: TileWidth.self, value: tile.tile.width)
                            .transition(.opacity)
                        if tile.id == lastAlert, let first = tiles.first { AlertLine(color: first.tile.tint.from).transition(.opacity) }
                    }
                }
            }
        }
    }
}

/// Between the alerts and all else, in the colour of the first of them. As a tile among tiles it has the same room above and below.
private struct AlertLine: View {
    let color: Color
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        LinearGradient(colors: [color.opacity(0), color.opacity(contrast == .increased ? 1 : 0.8), color.opacity(0)], startPoint: .leading, endPoint: .trailing)
            .frame(height: 1)
            .padding(.vertical, 3)
            .accessibilityHidden(true)
    }
}
