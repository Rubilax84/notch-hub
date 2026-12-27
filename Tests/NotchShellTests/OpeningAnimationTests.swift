import AppKit
@testable import NotchShell
import SwiftUI
import Testing

/// Looks at the frames of the animation: the surface must grow out of the notch, not travel to it.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct OpeningAnimationTests {
    private let screen = Screen(id: 9, frame: CGRect(x: -20000, y: -20000, width: 1512, height: 982), notch: CGSize(width: 185, height: 32))

    private struct Frame { let top: CGFloat, centre: CGFloat, width: CGFloat }

    /// The opaque part of the window, in screen coordinates.
    private func frame(of panel: NSPanel) -> Frame? {
        guard let view = panel.contentView, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let scale = CGFloat(bitmap.pixelsWide) / view.bounds.width
        func isOpaque(_ x: Int, _ y: Int) -> Bool { (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.95 }
        guard let top = (0..<bitmap.pixelsHigh).first(where: { isOpaque(bitmap.pixelsWide / 2, $0) }) else { return nil }
        let row = min(top + Int(12 * scale), bitmap.pixelsHigh - 1)
        let opaque = (0..<bitmap.pixelsWide).filter { isOpaque($0, row) }
        guard let first = opaque.first, let last = opaque.last else { return nil }
        return Frame(top: panel.frame.maxY - CGFloat(top) / scale, centre: panel.frame.minX + CGFloat(first + last + 1) / 2 / scale, width: CGFloat(last - first + 1) / scale)
    }

    private func frames(of panel: NSPanel) async throws -> [Frame] {
        var frames: [Frame] = []
        for _ in 0..<40 {
            if let frame = frame(of: panel) { frames.append(frame) }
            try await Task.sleep(for: .milliseconds(12))
        }
        return frames
    }

    private final class Shell { var surface: SurfaceController? }

    @Test func growsOutOfTheNotchAndBackIntoIt() async throws {
        let shell = Shell(), signal = HubSignal(state: .working, count: 1, label: "")
        // The real shell brings every surface up to date the moment one closes.
        let update = { shell.surface?.update(screen: screen, surface: .notch(screen.notch!), signal: signal) }
        let surface = SurfaceController(screen: screen, surface: .notch(screen.notch!), signal: signal,
                                        title: "T", onClose: { update() }) { _ in Color.clear.frame(height: 200) }
        shell.surface = surface
        defer { surface.remove() }
        let panel = try #require(surface.panel)
        try await Task.sleep(for: .milliseconds(200))

        surface.handle(.clicked)
        let opening = try await frames(of: panel)
        surface.handle(.dismissed)
        let closing = try await frames(of: panel)

        for frame in opening + closing {
            #expect(abs(frame.top - screen.frame.maxY) < 1, "\(screen.frame.maxY - frame.top) below the top at width \(frame.width)")
            #expect(abs(frame.centre - screen.frame.midX) < 2, "off by \(frame.centre - screen.frame.midX) at width \(frame.width)")
        }
        let between = opening.filter { $0.width > 260 && $0.width < 410 }
        #expect(!between.isEmpty, "no frame between closed and open was seen")
        #expect(closing.contains { $0.width > 260 && $0.width < 410 }, "it vanished: no frame between open and closed was seen")
        #expect(opening.last!.width > 410 && closing.last!.width < 260)
    }
}
