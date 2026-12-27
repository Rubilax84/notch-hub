import CoreGraphics
@testable import NotchShell
import Testing

/// What a Mac reports about one of its displays, with only the sizes given: where it stands does not matter to the hub.
struct Report: CustomTestStringConvertible, Sendable {
    let name: String
    let size: CGSize
    var gap = CGSize.zero
    /// 0: as high as the gap, which is all a Mac with a notch needs.
    var menuBar: CGFloat = 0
    /// How far the gap stands from the middle of the display: on some Macs it is half a point.
    var shift: CGFloat = 0

    var testDescription: String { "\(name), \(size.width) x \(size.height), gap \(gap.width) x \(gap.height), \(shift) off the middle" }

    /// Far from every display there is, so that a test run shows nothing.
    var frame: CGRect { CGRect(origin: CGPoint(x: -20000, y: -20000), size: size) }

    /// The hole in the menu bar.
    var hole: CGRect { CGRect(x: frame.midX - gap.width / 2 + shift, y: frame.maxY - gap.height, width: gap.width, height: gap.height) }

    var camera: Camera? {
        var visible = frame
        visible.size.height -= max(menuBar, gap.height)
        let side = { (width: CGFloat) in gap == .zero ? nil : CGRect(x: 0, y: 0, width: width, height: gap.height) }
        return Camera(display: frame, visible: visible, safeTop: gap.height, left: side(hole.minX - frame.minX), right: side(frame.maxX - hole.maxX))
    }

    var screen: Screen { Screen(id: 9, frame: frame, camera: camera) }

    func shifted(by shift: CGFloat) -> Report {
        var other = self
        other.shift = shift
        return other
    }
}

/// Every measured row of docs/displays.md. The app has no such table: it goes by what the Mac reports.
extension Report {
    static let notches: [Report] = [
        Report(name: "Pro 14, default", size: CGSize(width: 1512, height: 982), gap: CGSize(width: 185, height: 32)),
        Report(name: "Pro 14, more space", size: CGSize(width: 1800, height: 1169), gap: CGSize(width: 220, height: 38)),
        Report(name: "Pro 16", size: CGSize(width: 1728, height: 1117), gap: CGSize(width: 185, height: 32)),
        Report(name: "Air 15, larger text", size: CGSize(width: 1024, height: 663), gap: CGSize(width: 111, height: 20)),
        Report(name: "Air 15", size: CGSize(width: 1280, height: 828), gap: CGSize(width: 139, height: 25)),
        Report(name: "Air 15, default", size: CGSize(width: 1440, height: 932), gap: CGSize(width: 156, height: 28)),
        Report(name: "Air 15", size: CGSize(width: 1710, height: 1107), gap: CGSize(width: 185, height: 33.5)),
        Report(name: "Air 15, more space", size: CGSize(width: 1920, height: 1243), gap: CGSize(width: 208, height: 37.5)),
        Report(name: "Air 13", size: CGSize(width: 1710, height: 1112), gap: CGSize(width: 209, height: 38)),
        Report(name: "Air 13 M4", size: CGSize(width: 1470, height: 956), gap: CGSize(width: 179, height: 32)),
    ].flatMap { [$0, $0.shifted(by: 0.5)] }

    static let islands: [Report] = [
        Report(name: "Pro 14 PROLED", size: CGSize(width: 1512, height: 993), gap: CGSize(width: 59, height: 40), menuBar: 45),
        // Not measured as a gap: should macOS report the island as wide as it draws it while the microphone is on.
        Report(name: "Pro 14 PROLED, widened", size: CGSize(width: 1512, height: 993), gap: CGSize(width: 140, height: 40), menuBar: 45),
    ].flatMap { [$0, $0.shifted(by: 0.5)] }

    static let plain: [Report] = [
        Report(name: "Neo", size: CGSize(width: 1204, height: 753), menuBar: 24),
        Report(name: "Pro 14, a scale below the notch", size: CGSize(width: 1512, height: 945), menuBar: 24),
        Report(name: "external", size: CGSize(width: 2560, height: 1440), menuBar: 30),
    ]
}
