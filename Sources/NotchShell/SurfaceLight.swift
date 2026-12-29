import AppKit
import SwiftUI

/// The light around one closed surface: it breathes once, and then nothing of it is left.
@MainActor
final class SurfaceLight {
    /// What the edge of the surface does meanwhile.
    enum Phase: Equatable {
        /// It shows what lasts.
        case none
        /// The light outside is all there is.
        case breathing
        /// With Reduce Motion this is in place of the breath.
        case still(Color)
    }

    /// As long as the edge stands in place of a breath.
    static let stillness = Duration.seconds(2.8)

    private let tell: (Phase) -> Void
    private let sleep: @Sendable (Duration) async throws -> Void
    private(set) var panel: NotchPanel?
    private var course: (what: Happening.Weight, run: Task<Void, Never>)?

    init(sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }, tell: @escaping (Phase) -> Void) { (self.sleep, self.tell) = (sleep, tell) }

    /// `surface` is the window it lies behind, `form` the drawn shape in it and `top` the edge of the display, both in screen coordinates.
    func breathe(_ happening: Happening, around shape: NotchShape, _ form: CGRect, below top: CGFloat, behind surface: NSWindow, isStill: Bool) {
        if let course, course.what >= happening.weight { return } // several within a moment are one light
        end()
        if isStill {
            tell(.still(happening.color))
            course = (happening.weight, Task { [weak self, sleep] in
                try? await sleep(Self.stillness)
                if !Task.isCancelled { self?.end() }
            })
            return
        }
        let breath = Breath(hue: happening.color.hue, leavesEdge: happening.weight.lasts)
        show(breath, around: shape, form, below: top, behind: surface)
        tell(.breathing)
        course = (happening.weight, Task { [weak self, sleep, tell] in
            try? await sleep(.seconds(breath.fade.lowerBound))
            guard !Task.isCancelled else { return }
            tell(.none) // what stays comes while the light goes
            try? await sleep(.seconds(Breath.length - breath.fade.lowerBound))
            if !Task.isCancelled { self?.end() }
        })
    }

    /// At once: the hub opens, what it was about is over, or the surface has another form.
    func end() {
        guard let course else { return }
        course.run.cancel()
        self.course = nil
        panel?.fadeAway()
        panel = nil
        tell(.none)
    }

    /// A window of its own, there only for this time: the surface's own is no larger than what is drawn, so that every click beside it goes to
    /// what lies below. This one takes none at all.
    private func show(_ breath: Breath, around shape: NotchShape, _ form: CGRect, below top: CGFloat, behind surface: NSWindow) {
        var frame = form.insetBy(dx: -BreathView.reach, dy: -BreathView.reach).integral
        frame.size.height = min(frame.maxY, top) - frame.minY // another display may lie above
        let view = BreathView(breath, around: shape, form: form.offsetBy(dx: -frame.minX, dy: -frame.minY), size: frame.size), panel = NotchPanel(view: view)
        panel.ignoresMouseEvents = true
        panel.setAccessibilityElement(false)
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
        panel.order(.below, relativeTo: surface.windowNumber)
        self.panel = panel
    }
}

private extension Color {
    var hue: Double { NSColor(self).usingColorSpace(.sRGB).map { Double($0.hueComponent) } ?? 0 }
}
