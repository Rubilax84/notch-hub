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
        let shell = Shell(), signal = HubSignal.busy(.ongoing, "1")
        let screen = report.screen, place = Surface.notch(report.hole)
        // The real shell brings every surface up to date the moment one closes.
        let update = { shell.surface?.update(screen: screen, surface: place, signal: signal) }
        let surface = SurfaceController(screen: screen, surface: place, signal: signal,
                                        onChange: { if !$1.isOpen { update() } }) { _, _ in Color.clear.frame(height: 200) }
        shell.surface = surface
        defer { surface.remove() }
        let panel = try #require(surface.panel)
        try await Task.sleep(for: .milliseconds(200))

        var open: SurfaceFrame?
        let (opening, closing) = try await SurfaceFrame.film(panel, opens: { surface.handle(.clicked) }, closes: {
            open = SurfaceFrame(of: panel)
            surface.handle(.dismissed)
        })
        let closed = try #require(SurfaceFrame(of: panel)), opened = try #require(open)

        // On its way each edge is measured to the nearest point of the display.
        for frame in opening + closing {
            #expect(abs(frame.top - report.hole.maxY) < 1, "\(report.hole.maxY - frame.top) below the top at width \(frame.width)")
            #expect(abs(frame.centre - report.hole.midX) <= 0.5, "off by \(frame.centre - report.hole.midX) at width \(frame.width)")
        }
        // At rest it is exact. An average over the film would not be: glass that fades is drawn as a box as wide as the window, whose
        // middle may be half a point off, and it is chance how many frames catch that.
        for frame in [opened, closed] { #expect(abs(frame.centre - report.hole.midX) < 0.1, "\(frame.centre - report.hole.midX) to the side at width \(frame.width)") }
        #expect(opening.contains { $0.isBetween }, "no frame between closed and open was seen")
        #expect(closing.contains { $0.isBetween }, "it vanished: no frame between open and closed was seen")
        #expect(opened.width > 410 && closed.width < 260)
    }
}
