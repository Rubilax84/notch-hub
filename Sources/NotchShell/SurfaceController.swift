import AppKit
import SwiftUI

/// The hub on one display: its window, and when it opens and closes.
@MainActor
final class SurfaceController {
    struct Delays {
        /// The pointer crosses the notch on its way to a display above; only a stop opens it.
        var rest = Duration.milliseconds(140)
        var leave = Duration.milliseconds(300)
        /// The window shrinks after the closing animation, so that nothing is cut off.
        var shrink = Motion.settled
    }

    let model: SurfaceModel
    private(set) var screen: Screen
    private let delays: Delays
    private let onClose: () -> Void
    private(set) var panel: NotchPanel?
    private var pointerTimer: Task<Void, Never>?
    private var shrinkTimer: Task<Void, Never>?

    init(
        screen: Screen, surface: Surface, signal: HubSignal, title: String, delays: Delays = Delays(),
        onClose: @escaping () -> Void, content: @escaping (_ dismiss: @escaping () -> Void) -> some View
    ) {
        self.screen = screen
        self.delays = delays
        self.onClose = onClose
        model = SurfaceModel(signal: signal, surface: surface)
        let panel = NotchPanel(content: SurfaceView(
            model: model, title: title,
            onHover: { [weak self] in self?.pointer(isInside: $0) },
            onClick: { [weak self] in self?.handle(.clicked) },
            content: { [weak self] in content { self?.handle(.dismissed) } }
        ))
        self.panel = panel
        panel.setFrame(model.layout.windowFrame(on: screen.frame, isOpen: false), display: true)
        panel.orderFrontRegardless()
    }

    func remove() {
        pointerTimer?.cancel()
        shrinkTimer?.cancel()
        guard let panel else { return }
        self.panel = nil
        panel.ignoresMouseEvents = true
        NSAnimationContext.runAnimationGroup { _ in panel.animator().alphaValue = 0 } completionHandler: {
            MainActor.assumeIsolated { panel.orderOut(nil) }
        }
    }

    func update(screen: Screen, surface: Surface, signal: HubSignal) {
        let moved = screen.frame != self.screen.frame
        self.screen = screen
        let next = SurfaceLayout(surface: surface, isQuiet: signal.state == .quiet)
        fitWindow(to: next, isOpen: model.mode.isOpen, atOnce: moved)
        if model.surface != surface { model.surface = surface }
        if model.signal != signal { model.signal = signal }
    }

    func pointer(isInside: Bool) {
        pointerTimer?.cancel()
        let (delay, event) = isInside ? (delays.rest, NotchEvent.pointerRested) : (delays.leave, .pointerLeft)
        pointerTimer = Task { [weak self] in
            try? await Task.sleep(for: delay)
            if !Task.isCancelled { self?.handle(event) }
        }
    }

    /// A click anywhere on the Mac, in screen coordinates.
    func clicked(at point: CGPoint) {
        if model.mode.isOpen, !drawnFrame.contains(point) { handle(.clickedElsewhere) }
    }

    func handle(_ event: NotchEvent) {
        let next = NotchModeReducer.reduce(model.mode, event)
        guard next != model.mode else { return }
        let closes = !next.isOpen
        fitWindow(to: model.layout, isOpen: next.isOpen)
        model.mode = next
        if closes { onClose() }
    }

    private var drawnFrame: CGRect {
        let window = model.layout.windowFrame(on: screen.frame, isOpen: model.mode.isOpen)
        return CGRect(
            x: window.midX - model.drawnSize.width / 2, y: window.maxY - model.drawnSize.height,
            width: model.drawnSize.width, height: model.drawnSize.height
        )
    }

    /// The window grows before the content changes, and the content is laid out in it at once.
    /// Otherwise the move to the new middle and top of the window would join the animation,
    /// and the surface would travel to the notch instead of growing out of it.
    ///
    /// It shrinks only after the content has: whoever asks, a surface that is still closing is not cut off.
    private func fitWindow(to layout: SurfaceLayout, isOpen: Bool, atOnce: Bool = false) {
        guard let panel else { return }
        shrinkTimer?.cancel()
        let frame = layout.windowFrame(on: screen.frame, isOpen: isOpen)
        if atOnce || frame.contains(panel.frame) {
            panel.setFrame(frame, display: true)
            panel.contentView?.layoutSubtreeIfNeeded()
            return
        }
        shrinkTimer = Task { [weak self, delays] in
            try? await Task.sleep(for: delays.shrink)
            guard !Task.isCancelled else { return }
            self?.panel?.setFrame(frame, display: true)
        }
    }
}
