import AppKit
import SwiftUI

/// Where a light lies: around which form, in screen coordinates, and below which edge of the display.
struct LightPlace: Equatable {
    let shape: NotchShape
    let form: CGRect
    let top: CGFloat
}

/// The light around one closed surface: it breathes once for what has just happened, and a calm glow stays for what lasts.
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

    private struct Glow: Equatable {
        let color: Color
        let place: LightPlace
    }

    /// As long as the edge stands in place of a breath.
    static let stillness = Duration.seconds(2.8)

    private let tell: (Phase) -> Void
    private let sleep: @Sendable (Duration) async throws -> Void
    private(set) var panel: NotchPanel?
    private var course: (what: Happening.Weight, run: Task<Void, Never>)?
    var isBreathing: Bool { course != nil && panel != nil }
    /// What the panel shows once no breath runs.
    private var glow: Glow?
    /// What is to glow, and behind which window. A breath may still be over it.
    private var wanted: (glow: Glow, surface: NSWindow)?

    init(sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }, tell: @escaping (Phase) -> Void) { (self.sleep, self.tell) = (sleep, tell) }

    /// `surface` is the window it lies behind.
    func breathe(_ happening: Happening, at place: LightPlace, behind surface: NSWindow, isStill: Bool) {
        if let course, course.what >= happening.weight { return } // several within a moment are one light
        end()
        if isStill {
            tell(.still(happening.color))
            course = (happening.weight, Task { [weak self, sleep] in
                try? await sleep(Self.stillness)
                guard !Task.isCancelled else { return }
                self?.tell(.none)
                self?.finish()
            })
            return
        }
        let lasts = happening.weight.lasts
        show(Breath(hue: happening.color.hue, staysLit: lasts), isCalm: false, at: place, behind: surface)
        if lasts { glow = Glow(color: happening.color, place: place) }
        tell(.breathing)
        course = (happening.weight, Task { [weak self, sleep, tell] in
            try? await sleep(.seconds(Breath.fade))
            guard !Task.isCancelled else { return }
            tell(.none) // the edge comes while the light grows calm
            try? await sleep(.seconds(Breath.length - Breath.fade))
            if !Task.isCancelled { self?.finish() }
        })
    }

    /// The glow of what lasts, `nil` for none. It comes after a breath for something else, and ends one that was for what is over.
    func rest(_ color: Color?, at place: LightPlace, behind surface: NSWindow) {
        let next = color.map { Glow(color: $0, place: place) }
        if course != nil, glow != nil, glow != next { end() }
        wanted = next.map { ($0, surface) }
        if course == nil { settle() }
    }

    /// At once: the hub opens, or the surface has another form.
    func end() {
        wanted = nil
        takeAway()
        guard let course else { return }
        course.run.cancel()
        self.course = nil
        tell(.none)
    }

    private func finish() {
        course = nil
        settle()
    }

    private func settle() {
        if let glow, glow == wanted?.glow { return }
        takeAway()
        guard let wanted else { return }
        show(Breath(hue: wanted.glow.color.hue, staysLit: true), isCalm: true, at: wanted.glow.place, behind: wanted.surface)
        panel?.fadeIn()
        glow = wanted.glow
    }

    private func takeAway() {
        panel?.fadeAway()
        (panel, glow) = (nil, nil)
    }

    /// A window of its own: the surface's own is no larger than what is drawn, so that every click beside it goes to what lies below.
    /// This one takes none at all.
    private func show(_ breath: Breath, isCalm: Bool, at place: LightPlace, behind surface: NSWindow) {
        let form = place.form
        var frame = form.insetBy(dx: -BreathView.reach, dy: -BreathView.reach).integral
        frame.size.height = min(frame.maxY, place.top) - frame.minY // another display may lie above
        let view = BreathView(breath, isCalm: isCalm, around: place.shape, form: form.offsetBy(dx: -frame.minX, dy: -frame.minY), size: frame.size), panel = NotchPanel(view: view)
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
