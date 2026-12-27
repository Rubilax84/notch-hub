import AppKit
import SwiftUI

/// The hub on one display: its window, and when it opens and closes.
@MainActor
final class SurfaceController {
    struct Delays {
        /// The pointer crosses the notch on its way to a display above; only a stop opens it.
        var rest = Duration.milliseconds(200)
        var leave = Duration.milliseconds(300)
        /// The window shrinks after the closing animation, so that nothing is cut off.
        var shrink = Duration.milliseconds(400)
    }

    let model: SurfaceModel
    private(set) var screen: Screen
    private let delays: Delays
    private let onClose: () -> Void
    private var panel: NotchPanel?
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
        panel.setFrame(frame, display: true)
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
        self.screen = screen
        let grows = SurfaceLayout(surface: surface, isQuiet: signal.state == .quiet).compactWidth >= model.layout.compactWidth
        if model.surface != surface { model.surface = surface }
        if model.signal != signal { model.signal = signal }
        fitWindow(now: grows)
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
        model.mode = next
        fitWindow(now: next.isOpen)
        if closes { onClose() }
    }

    private var frame: CGRect { model.layout.windowFrame(on: screen.frame, isOpen: model.mode.isOpen) }

    private var drawnFrame: CGRect {
        let window = frame
        return CGRect(
            x: window.midX - model.drawnSize.width / 2, y: window.maxY - model.drawnSize.height,
            width: model.drawnSize.width, height: model.drawnSize.height
        )
    }

    private func fitWindow(now: Bool) {
        shrinkTimer?.cancel()
        if now {
            panel?.setFrame(frame, display: true)
            return
        }
        shrinkTimer = Task { [weak self, delays] in
            try? await Task.sleep(for: delays.shrink)
            guard !Task.isCancelled, let self else { return }
            panel?.setFrame(frame, display: true)
        }
    }
}
