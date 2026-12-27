import AppKit
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

/// Looks at the frames of the animation: the surface must grow out of the notch, not travel to it.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct OpeningAnimationTests {
    private final class Shell { var surface: SurfaceController? }

    /// Also from a notch that stands and ends between two points.
    @Test(arguments: [Report.notches[0], Report(name: "halves", size: CGSize(width: 1710, height: 1107), gap: CGSize(width: 185, height: 33.5), shift: 0.5)])
    func growsOutOfTheNotchAndBackIntoIt(report: Report) async throws {
        let shell = Shell(), signal = HubSignal(state: .working, count: 1, label: "")
        let screen = report.screen, place = Surface.notch(report.hole)
        // The real shell brings every surface up to date the moment one closes.
        let update = { shell.surface?.update(screen: screen, surface: place, signal: signal) }
        let surface = SurfaceController(screen: screen, surface: place, signal: signal,
                                        title: "T", onChange: { if !$1.isOpen { update() } }) { _, _ in Color.clear.frame(height: 200) }
        shell.surface = surface
        defer { surface.remove() }
        let panel = try #require(surface.panel)
        try await Task.sleep(for: .milliseconds(200))

        let (opening, closing) = try await SurfaceFrame.film(panel, opens: { surface.handle(.clicked) }, closes: { surface.handle(.dismissed) })

        for frame in opening + closing {
            #expect(abs(frame.top - report.hole.maxY) < 1, "\(report.hole.maxY - frame.top) below the top at width \(frame.width)")
            #expect(abs(frame.centre - report.hole.midX) <= 0.5, "off by \(frame.centre - report.hole.midX) at width \(frame.width)")
        }
        // A single frame is measured to the nearest point of the display; all of them together stand in the middle.
        for frames in [opening, closing] {
            let drift = frames.map { $0.centre - report.hole.midX }.reduce(0, +) / CGFloat(frames.count)
            #expect(abs(drift) < 0.2, "\(drift) to the side")
        }
        #expect(opening.contains { $0.isBetween }, "no frame between closed and open was seen")
        #expect(closing.contains { $0.isBetween }, "it vanished: no frame between open and closed was seen")
        #expect(opening.last!.width > 410 && closing.last!.width < 260)
    }
}
