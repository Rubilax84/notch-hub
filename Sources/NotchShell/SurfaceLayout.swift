import CoreGraphics

/// Sizes of the hub on one display, in points.
struct SurfaceLayout: Equatable {
    static let openWidth: CGFloat = 420
    static let openHeightLimit: CGFloat = 480
    /// The width Live Activities ask a compact view to fit in.
    static let sideWidth: CGFloat = 28
    /// Room for the shadow of the open surface.
    static let shadowMargin = CGSize(width: 44, height: 52)
    private static let capsuleHeight: CGFloat = 26 // with the gap it stays inside the 30 pt menu bar
    private static let capsuleGap: CGFloat = 2

    /// How much the closed surface tells.
    enum Compact {
        case nothing
        /// Something wants attention and is shown on another display.
        case dot
        /// A symbol and a number.
        case count
    }

    let surface: Surface
    let compact: Compact

    init(surface: Surface, compact: Compact) {
        self.surface = surface
        self.compact = compact
    }

    init(surface: Surface, signal: HubSignal) {
        self.init(surface: surface, compact: signal.attention != nil ? .dot : signal.state == .quiet ? .nothing : .count)
    }

    /// The height of the top row, which stands beside the camera where there is one.
    func rowHeight(isOpen: Bool) -> CGFloat {
        switch surface {
        case .notch(let size): size.height
        case .capsule: isOpen ? 42 : Self.capsuleHeight
        }
    }

    /// The width in the middle of the row that the camera takes.
    var cameraWidth: CGFloat {
        switch surface {
        case .notch(let size): size.width
        case .capsule: 0
        }
    }

    var compactWidth: CGFloat {
        switch (compact, surface) {
        case (.nothing, _): cameraWidth
        case (.dot, .capsule): Self.capsuleHeight // a circle
        case (.dot, .notch), (.count, _): cameraWidth + 2 * Self.sideWidth
        }
    }

    /// The outward curve where the notch meets the edge of the display.
    func flare(isOpen: Bool) -> CGFloat {
        guard case .notch = surface, isOpen || compact != .nothing else { return 0 }
        return isOpen ? 10 : 6
    }

    func bottomRadius(isOpen: Bool) -> CGFloat {
        if isOpen { return 24 }
        return surface == .capsule ? Self.capsuleHeight / 2 : 9
    }

    /// The window: top centre of the display, no larger than what is drawn in it at the time.
    func windowFrame(on screen: CGRect, isOpen: Bool) -> CGRect {
        let width = isOpen
            ? Self.openWidth + 2 * flare(isOpen: true) + 2 * Self.shadowMargin.width
            : compactWidth + 2 * flare(isOpen: false)
        let height = isOpen ? Self.openHeightLimit + Self.shadowMargin.height : rowHeight(isOpen: false)
        let gap = surface == .capsule ? Self.capsuleGap : 0
        return CGRect(x: screen.midX - width / 2, y: screen.maxY - gap - height, width: width, height: height)
    }
}
