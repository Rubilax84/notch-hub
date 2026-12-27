import AppKit
import SwiftUI

/// The hub on one display: when it opens and closes.
@MainActor
final class SurfaceController {
    struct Delays {
        /// The pointer crosses the notch on its way to a display above; only a stop opens it.
        var rest = Duration.milliseconds(140)
        var leave = Duration.milliseconds(300)
        var shrink = Motion.settled
    }

    let model: SurfaceModel
    private let delays: Delays
    private let onChange: (_ old: NotchMode, _ new: NotchMode) -> Void
    private var window: SurfaceWindow?
    private var pointerTimer: Task<Void, Never>?

    init(
        screen: Screen, surface: Surface, signal: HubSignal, title: String, delays: Delays = Delays(),
        onChange: @escaping (_ old: NotchMode, _ new: NotchMode) -> Void,
        content: @escaping (_ page: HubPage, _ dismiss: @escaping () -> Void) -> some View
    ) {
        self.delays = delays
        self.onChange = onChange
        model = SurfaceModel(signal: signal, surface: surface, place: DisplayPlace(screen))
        let view = SurfaceView(
            model: model, title: title,
            onHover: { [weak self] in self?.pointer(isInside: $0) },
            onClick: { [weak self] in self?.handle(.clicked) },
            content: { [weak self] page in content(page) { self?.handle(.dismissed) } }
        )
        window = SurfaceWindow(content: view, frame: model.layout.windowFrame(on: screen.frame, isOpen: false), shrinkDelay: delays.shrink)
    }

    var panel: NotchPanel? { window?.panel }

    func remove() {
        pointerTimer?.cancel()
        window?.remove()
    }

    func update(screen: Screen, surface: Surface, signal: HubSignal) {
        let place = DisplayPlace(screen)
        let frame = SurfaceLayout(surface: surface, signal: signal).windowFrame(on: place.frame, isOpen: model.mode.isOpen)
        window?.fit(to: frame, atOnce: place != model.place)
        if model.place != place { model.place = place }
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
        let old = model.mode, new = NotchModeReducer.reduce(old, event)
        guard new != old else { return }
        if new.isOpen != old.isOpen { window?.fit(to: model.layout.windowFrame(on: model.place.frame, isOpen: new.isOpen)) }
        model.mode = new
        onChange(old, new)
    }

    private var drawnFrame: CGRect {
        let window = model.layout.windowFrame(on: model.place.frame, isOpen: model.mode.isOpen)
        return CGRect(
            x: window.midX - model.drawnSize.width / 2, y: window.maxY - model.drawnSize.height,
            width: model.drawnSize.width, height: model.drawnSize.height
        )
    }
}
