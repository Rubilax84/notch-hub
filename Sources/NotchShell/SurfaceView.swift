import SwiftUI

/// Where an open surface stands. A content that must notice being moved can watch it.
public struct DisplayPlace: Equatable, Sendable {
    let display: Screen.ID
    let frame: CGRect

    init(_ screen: Screen) { (display, frame) = (screen.id, screen.frame) }
}

extension EnvironmentValues {
    @Entry public var displayPlace: DisplayPlace?
    /// How tall the content of an open surface may be.
    @Entry public var contentHeightLimit = SurfaceLayout.tallest
    @Entry public var hubVisit = HubVisit()
}

@MainActor @Observable
final class SurfaceModel {
    var mode = NotchMode.collapsed
    var signal: HubSignal
    var surface: Surface
    var place: DisplayPlace
    var visit: HubVisit
    var light = SurfaceLight.Phase.none
    /// While the displays sleep nobody sees the overview, and nothing would hold back what moves in it: it would take a whole core.
    var isAwake = true
    /// What is drawn now, without the empty rest of the window.
    @ObservationIgnored var drawnSize = CGSize.zero

    init(signal: HubSignal, surface: Surface, place: DisplayPlace) {
        self.signal = signal
        self.surface = surface
        self.place = place
        visit = HubVisit(on: place.display)
    }

    var layout: SurfaceLayout { SurfaceLayout(surface: surface, signal: signal, floor: place.frame.minY) }

    /// The colour of the still edge: of the most important thing that lasts, or what stands in place of a breath.
    var edge: Color? {
        switch light {
        case _ where mode.isOpen: nil
        case .none: signal.happenings.filter(\.weight.lasts).foremost?.color
        case .breathing: nil
        case .still(let color): color
        }
    }
}

/// What the user does with the closed surface.
struct SurfaceTouch {
    let hover: (Bool) -> Void
    let click: () -> Void
    let words: WordsTouch
}

/// The black surface around the camera: a compact row, and the content under it when open.
struct SurfaceView<Content: View>: View {
    let model: SurfaceModel
    let commands: [MenuCommand]
    let touch: SurfaceTouch
    @ViewBuilder let content: (HubPage) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isOpen: Bool { model.mode.isOpen }
    private var shape: NotchShape { model.layout.shape(isOpen: isOpen) }

    var body: some View {
        ZStack(alignment: .top) {
            if isOpen {
                ZStack(alignment: .top) {
                    page(model.mode.page).id(model.mode.page).transition(Motion.swap)
                }
                .frame(width: SurfaceLayout.openWidth)
                .transition(Motion.content(scale: model.layout.compactWidth / SurfaceLayout.openWidth))
            } else {
                compactRow
                    .frame(width: model.layout.compactWidth, height: model.layout.rowHeight(isOpen: false) + model.layout.stripHeight, alignment: .top)
                    .transition(Motion.compact)
            }
        }
        .frame(width: isOpen ? SurfaceLayout.openWidth : model.layout.compactWidth, alignment: .top)
        .padding(.horizontal, model.layout.flare(isOpen: isOpen))
        .clipShape(shape)
        .background {
            SurfaceBackground(shape: shape, isOpen: isOpen, housingHeight: model.layout.cameraWidth > 0 ? model.layout.rowHeight(isOpen: isOpen) : 0)
        }
        .overlay { StillEdge(shape: shape, color: model.edge) }
        .contentShape(shape)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { model.drawnSize = $0 }
        .onHover(perform: touch.hover)
        .onTapGesture(perform: touch.click)
        .contextMenu { SurfaceMenu(commands: commands) }
        .animation(isOpen ? Motion.opening : Motion.closing, value: model.mode)
        .animation(Motion.change, value: model.signal)
        .transaction { if reduceMotion { $0.animation = nil } }
        .offset(model.layout.topInWindow)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
        .environment(\.displayPlace, model.place)
    }

    private func page(_ page: HubPage) -> some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: model.layout.rowHeight(isOpen: true))
            if model.isAwake || page == .attention { content(page) } // a request is never touched
        }
        .overlayPreferenceValue(HubTitle.Key.self, alignment: .top) { title in
            header(page, named: title).frame(height: model.layout.rowHeight(isOpen: true))
        }
        .environment(\.contentHeightLimit, model.layout.openHeightLimit - model.layout.rowHeight(isOpen: true))
        .environment(\.hubVisit, model.visit)
        .environment(\.appearsActive, true) // the window never takes the keyboard, and buttons in such a window look switched off
    }

    private func header(_ page: HubPage, named title: HubTitle?) -> some View {
        let attention = page == .attention ? model.signal.attention : nil
        return SurfaceHeader(
            title: attention.map { HubTitle(text: $0.title) } ?? title ?? HubTitle(text: model.signal.title),
            detail: attention?.detail, cameraWidth: model.layout.cameraWidth
        ) { SurfaceMenu(commands: commands) }
    }

    private var compactRow: some View {
        VStack(spacing: 0) {
            CompactRow(signal: model.signal, layout: model.layout, touch: touch.words).frame(height: model.layout.rowHeight(isOpen: false))
            if model.layout.stripHeight > 0, let glance = model.signal.glance { StatusStrip(glance: glance, touch: touch.words).transition(Motion.compact) }
        }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(model.signal.label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, touch.click)
            .accessibilityActions {
                if let telling = model.signal.telling { Button("Open \(telling.title)", action: touch.words.click) }
            }
    }
}
