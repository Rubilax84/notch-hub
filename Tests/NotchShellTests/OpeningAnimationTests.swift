import AppKit
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

/// Looks at the frames of the animation: the surface must grow out of the notch, not travel to it.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct OpeningAnimationTests {
    private let screen = Screen(id: 9, frame: CGRect(x: -20000, y: -20000, width: 1512, height: 982), notch: CGSize(width: 185, height: 32))

    private final class Shell { var surface: SurfaceController? }

    @Test func growsOutOfTheNotchAndBackIntoIt() async throws {
        let shell = Shell(), signal = HubSignal(state: .working, count: 1, label: "")
        // The real shell brings every surface up to date the moment one closes.
        let update = { shell.surface?.update(screen: screen, surface: .notch(screen.notch!), signal: signal) }
        let surface = SurfaceController(screen: screen, surface: .notch(screen.notch!), signal: signal,
                                        title: "T", onChange: { if !$1.isOpen { update() } }) { _, _ in Color.clear.frame(height: 200) }
        shell.surface = surface
        defer { surface.remove() }
        let panel = try #require(surface.panel)
        try await Task.sleep(for: .milliseconds(200))

        let (opening, closing) = try await SurfaceFrame.film(panel, opens: { surface.handle(.clicked) }, closes: { surface.handle(.dismissed) })

        for frame in opening + closing {
            #expect(abs(frame.top - screen.frame.maxY) < 1, "\(screen.frame.maxY - frame.top) below the top at width \(frame.width)")
            #expect(abs(frame.centre - screen.frame.midX) < 2, "off by \(frame.centre - screen.frame.midX) at width \(frame.width)")
        }
        #expect(opening.contains { $0.isBetween }, "no frame between closed and open was seen")
        #expect(closing.contains { $0.isBetween }, "it vanished: no frame between open and closed was seen")
        #expect(opening.last!.width > 410 && closing.last!.width < 260)
    }
}
