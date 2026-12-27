import CoreGraphics

/// Sizes of the hub on one display, in points.
struct SurfaceLayout: Equatable {
    static let openWidth: CGFloat = 460
    /// More would be a window and no notch any more.
    static let tallest: CGFloat = 900
    /// What is left free below the open surface and its shadow.
    private static let bottomGap: CGFloat = 8
    /// The corner of a tile and the margin beside it together, so that both corners have one centre.
    static let openRadius: CGFloat = 34
    /// The width Live Activities ask a compact view to fit in.
    static let sideWidth: CGFloat = 28
    /// Room for the shadow of the open surface.
    static let shadowMargin = CGSize(width: 44, height: 52)
    /// Below this the open row would cut its button. It stays black, so a lower housing is still one piece with it.
    private static let openRowLimit: CGFloat = 28
    private static let capsuleHeight: CGFloat = 26 // with the gap it stays inside the 30 pt menu bar
    private static let capsuleGap: CGFloat = 2

    /// How much the closed surface tells.
    enum Compact {
        case nothing
        /// Something wants attention and is shown on another display.
        case dot
        /// A symbol and a few characters.
        case glance
    }

    let surface: Surface
    let compact: Compact
    /// The lower edge of the display.
    private let floor: CGFloat

    init(surface: Surface, compact: Compact, floor: CGFloat = -.infinity) {
        self.surface = surface
        self.compact = compact
        self.floor = floor
    }

    init(surface: Surface, signal: HubSignal, floor: CGFloat = -.infinity) {
        self.init(surface: surface, compact: signal.attention != nil ? .dot : signal.glance == nil ? .nothing : .glance, floor: floor)
    }

    /// How tall the open surface may be: as tall as the display lets it, so that little has to be scrolled.
    var openHeightLimit: CGFloat { min(top.y - floor - Self.shadowMargin.height - Self.bottomGap, Self.tallest) }

    /// The height of the top row, which stands beside the camera where there is one.
    func rowHeight(isOpen: Bool) -> CGFloat {
        switch surface {
        case .notch(let housing): isOpen ? max(housing.height, Self.openRowLimit) : housing.height
        case .capsule: isOpen ? 42 : Self.capsuleHeight
        }
    }

    /// The width in the middle of the row that the camera takes.
    var cameraWidth: CGFloat { surface.housing?.width ?? 0 }

    var compactWidth: CGFloat {
        switch (compact, surface) {
        case (.nothing, _): cameraWidth
        case (.dot, .capsule): Self.capsuleHeight // a circle
        case (.dot, .notch), (.glance, _): cameraWidth + 2 * Self.sideWidth
        }
    }

    /// The outward curve where the notch meets the edge of the display.
    func flare(isOpen: Bool) -> CGFloat {
        guard let housing = surface.housing, isOpen || compact != .nothing else { return 0 }
        return isOpen ? 10 : housing.height * 6 / 32
    }

    func bottomRadius(isOpen: Bool) -> CGFloat {
        if isOpen { return Self.openRadius }
        return surface.housing.map { $0.height * 9 / 32 } ?? Self.capsuleHeight / 2
    }

    /// The middle of the upper edge of what is drawn. The same open and closed.
    var top: CGPoint {
        switch surface {
        case .notch(let housing): CGPoint(x: housing.midX, y: housing.maxY)
        case .capsule(let point): CGPoint(x: point.x, y: point.y - Self.capsuleGap)
        }
    }

    /// The window, no larger than what is drawn in it at the time, in whole points: AppKit rounds a window down to them.
    func windowFrame(isOpen: Bool) -> CGRect {
        let width = isOpen
            ? Self.openWidth + 2 * flare(isOpen: true) + 2 * Self.shadowMargin.width
            : compactWidth + 2 * flare(isOpen: false)
        let height = isOpen ? openHeightLimit + Self.shadowMargin.height : rowHeight(isOpen: false)
        let half = (width / 2 + topInWindow.width).rounded(.up)
        let bottom = (top.y - height).rounded(.down)
        return CGRect(x: top.x.rounded(.down) - half, y: bottom, width: 2 * half, height: top.y.rounded(.up) - bottom)
    }

    /// From the middle of the window's upper edge to `top`: the part of a point the window cannot take.
    /// The same open and closed, or the surface would slide sideways as it opens.
    var topInWindow: CGSize { CGSize(width: top.x - top.x.rounded(.down), height: top.y.rounded(.up) - top.y) }
}
