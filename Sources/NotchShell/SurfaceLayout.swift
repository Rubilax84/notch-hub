import AppKit

/// Sizes of the hub on one display, in points.
struct SurfaceLayout: Equatable {
    static let openWidth: CGFloat = 460
    /// More would be a window and no notch any more.
    static let tallest: CGFloat = 900
    /// What is left free below the open surface and its shadow.
    private static let bottomGap: CGFloat = 8
    /// The corner of a window of the system.
    static let openRadius: CGFloat = 16
    /// The width Live Activities ask a compact view to fit in.
    static let sideWidth: CGFloat = 28
    /// Before the symbol of the capsule and after its words.
    static let capsulePadding: CGFloat = 11
    static let capsuleGapToWords: CGFloat = 6
    /// Between what the words are about and its state.
    static let gapToState: CGFloat = 8
    static let capsuleSymbolWidth: CGFloat = 18
    /// Longer ones are cut, their state never.
    private static let longestWords: CGFloat = 200
    /// Room for the shadow of the open surface.
    static let shadowMargin = CGSize(width: 44, height: 52)
    /// Below this the open row would cut its button. It stays black, so a lower housing is still one piece with it.
    private static let openRowLimit: CGFloat = 28
    /// The words under the camera, and the line of progress with the room below it.
    static let noteHeight: CGFloat = 20, lineHeight: CGFloat = 7
    /// The housing is black glass over the display and hides what lies under it. So much lower, the still edge goes all the way round.
    static let edgeHeight: CGFloat = 4
    private static let capsuleHeight: CGFloat = 26 // with the gap it stays inside the 30 pt menu bar
    private static let capsuleGap: CGFloat = 2
    /// Of a capsule with nothing to tell: plain and black as a notch, and as wide as the two sides of one.
    private static let restWidth = 2 * sideWidth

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
    /// How wide the words of the capsule are, 0 for none.
    let wordsWidth: CGFloat
    /// How far the closed notch reaches below the camera. A capsule has its words in itself.
    let stripHeight: CGFloat
    /// The lower edge of the display.
    private let floor: CGFloat

    init(surface: Surface, compact: Compact, words: [String] = [], hasNote: Bool = false, hasLine: Bool = false, hasEdge: Bool = false, floor: CGFloat = -.infinity) {
        self.surface = surface
        self.compact = compact
        self.floor = floor
        let telling = compact == .glance ? (hasNote ? Self.noteHeight : 0) + (hasLine ? Self.lineHeight : 0) : 0
        stripHeight = surface.housing == nil ? 0 : max(telling, hasEdge ? Self.edgeHeight : 0)
        wordsWidth = surface.housing == nil && compact == .glance ? Self.width(of: words) : 0
    }

    init(surface: Surface, signal: HubSignal, floor: CGFloat = -.infinity) {
        let telling = signal.telling
        self.init(
            surface: surface, compact: signal.attention != nil ? .dot : signal.glance == nil ? .nothing : .glance,
            words: telling.map { [$0.title, $0.widestState] } ?? [signal.glance?.inCapsule].compactMap(\.self),
            hasNote: telling != nil, hasLine: signal.glance?.progress != nil, hasEdge: signal.edge != nil, floor: floor
        )
    }

    /// In the font of `CompactRow`.
    private static func width(of words: [String]) -> CGFloat {
        guard !words.isEmpty else { return 0 }
        let base = NSFont.monospacedDigitSystemFont(ofSize: NSFont.preferredFont(forTextStyle: .callout).pointSize, weight: .bold)
        let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 0) } ?? base
        let widths = words.map { ($0 as NSString).size(withAttributes: [.font: font]).width.rounded(.up) + 1 }
        return min(widths.reduce(0, +) + CGFloat(words.count - 1) * gapToState, longestWords)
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
        case (.nothing, .notch): cameraWidth
        case (.nothing, .capsule): Self.restWidth
        case (.dot, .capsule): Self.capsuleHeight // a circle
        case (.glance, .capsule):
            2 * Self.capsulePadding + Self.capsuleSymbolWidth + (wordsWidth > 0 ? Self.capsuleGapToWords + wordsWidth : 0)
        case (.dot, .notch), (.glance, .notch): cameraWidth + 2 * Self.sideWidth
        }
    }

    /// The outward curve where the notch meets the edge of the display.
    func flare(isOpen: Bool) -> CGFloat {
        guard let housing = surface.housing, isOpen || compact != .nothing else { return 0 }
        return isOpen ? 10 : housing.height * 6 / 32
    }

    func shape(isOpen: Bool) -> NotchShape {
        NotchShape(flare: flare(isOpen: isOpen), bottomRadius: bottomRadius(isOpen: isOpen), roundsTop: surface.housing == nil)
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

    /// What is drawn of the closed surface, in screen coordinates.
    var closedForm: CGRect {
        let width = compactWidth + 2 * flare(isOpen: false), height = rowHeight(isOpen: false) + stripHeight
        return CGRect(x: top.x - width / 2, y: top.y - height, width: width, height: height)
    }

    /// The window, no larger than what is drawn in it at the time, in whole points: AppKit rounds a window down to them.
    func windowFrame(isOpen: Bool) -> CGRect {
        let width = isOpen ? Self.openWidth + 2 * flare(isOpen: true) + 2 * Self.shadowMargin.width : closedForm.width
        let height = isOpen ? openHeightLimit + Self.shadowMargin.height : closedForm.height
        let half = (width / 2 + topInWindow.width).rounded(.up)
        let bottom = (top.y - height).rounded(.down)
        return CGRect(x: top.x.rounded(.down) - half, y: bottom, width: 2 * half, height: top.y.rounded(.up) - bottom)
    }

    /// From the middle of the window's upper edge to `top`: the part of a point the window cannot take.
    /// The same open and closed, or the surface would slide sideways as it opens.
    var topInWindow: CGSize { CGSize(width: top.x - top.x.rounded(.down), height: top.y.rounded(.up) - top.y) }
}
