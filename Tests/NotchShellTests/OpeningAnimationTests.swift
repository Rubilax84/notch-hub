import AppKit
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

@MainActor @Suite(.timeLimit(.minutes(1)))
struct OpeningAnimationTests {
    private final class Shell { var surface: SurfaceController? }
    /// Also a notch that stands and ends between two points.
    private nonisolated static let reports = [Report.notches[0], Report(name: "halves", size: CGSize(width: 1710, height: 1107), gap: CGSize(width: 185, height: 33.5), shift: 0.5)]

    private func surface(on report: Report) -> SurfaceController {
        let shell = Shell(), signal = HubSignal.busy(.ongoing, "1"), place = Surface.notch(report.hole)
        // The real shell brings every surface up to date the moment one closes.
        let update = { shell.surface?.update(screen: report.screen, surface: place, signal: signal) }
        let surface = SurfaceController(screen: report.screen, surface: place, signal: signal,
                                        onChange: { if !$1.isOpen { update() } }) { _, _ in Color.clear.frame(height: 200) }
        shell.surface = surface
        return surface
    }

    @Test(arguments: reports) func atRestItStandsInTheMiddleOfTheNotch(report: Report) async throws {
        let surface = surface(on: report)
        defer { surface.remove() }
        let panel = try #require(surface.panel)
        func stands(_ isWide: Bool) -> Bool {
            SurfaceFrame(of: panel).map { abs($0.centre - report.hole.midX) < 0.1 && abs($0.top - report.hole.maxY) < 1 && (isWide ? $0.width > 410 : $0.width < 260) } == true
        }
        #expect(await eventually { stands(false) })
        surface.handle(.clicked)
        #expect(await eventually { stands(true) })
        surface.handle(.dismissed)
        #expect(await eventually { stands(false) })
    }

    /// Looks at the frames of the animation: the surface must grow out of the notch, not travel to it.
    @Test(.onlyByEye, arguments: reports) func growsOutOfTheNotchAndBackIntoIt(report: Report) async throws {
        let surface = surface(on: report)
        defer { surface.remove() }
        let panel = try #require(surface.panel)
        try await Task.sleep(for: .milliseconds(200))

        let (opening, closing) = try await SurfaceFrame.film(panel, opens: { surface.handle(.clicked) }, closes: {
            surface.handle(.dismissed)
        })
        // On its way each edge is measured to the nearest point of the display.
        for frame in opening + closing {
            #expect(abs(frame.top - report.hole.maxY) < 1, "\(report.hole.maxY - frame.top) below the top at width \(frame.width)")
            #expect(abs(frame.centre - report.hole.midX) <= 0.5, "off by \(frame.centre - report.hole.midX) at width \(frame.width)")
        }
        #expect(opening.contains { $0.isBetween }, "no frame between closed and open was seen")
        #expect(closing.contains { $0.isBetween }, "it vanished: no frame between open and closed was seen")
    }
}
