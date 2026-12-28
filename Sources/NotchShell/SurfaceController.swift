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
    private let switches: [any MenuSwitch]
    private let delays: Delays
    private let onChange: (_ old: NotchMode, _ new: NotchMode) -> Void
    private var window: SurfaceWindow?
    private var pointerTimer: Task<Void, Never>?

    init(
        screen: Screen, surface: Surface, signal: HubSignal, switches: [any MenuSwitch] = [], delays: Delays = Delays(),
        onChange: @escaping (_ old: NotchMode, _ new: NotchMode) -> Void,
        content: @escaping (_ page: HubPage, _ dismiss: @escaping () -> Void) -> some View
    ) {
        self.switches = switches
        self.delays = delays
        self.onChange = onChange
        model = SurfaceModel(signal: signal, surface: surface, place: DisplayPlace(screen))
        let view = SurfaceView(
            model: model, switches: switches,
            onHover: { [weak self] in self?.pointer(isInside: $0) },
            onClick: { [weak self] in self?.handle(.clicked) },
            content: { [weak self] page in content(page) { self?.handle(.dismissed) } }
        )
        window = SurfaceWindow(content: view, frame: model.layout.windowFrame(isOpen: false), shrinkDelay: delays.shrink)
    }

    var panel: NotchPanel? { window?.panel }

    func remove() {
        pointerTimer?.cancel()
        window?.remove()
    }

    func update(screen: Screen, surface: Surface, signal: HubSignal) {
        let place = DisplayPlace(screen)
        let frame = SurfaceLayout(surface: surface, signal: signal, floor: screen.frame.minY).windowFrame(isOpen: model.mode.isOpen)
        window?.fit(to: frame, atOnce: place != model.place || surface != model.surface)
        if model.place != place { model.place = place }
        if model.surface != surface { model.surface = surface }
        if model.signal != signal { model.signal = signal }
    }

    func pointer(isInside: Bool) {
        if isInside, !model.mode.isOpen { refreshSwitches() } // a right click opens the menu of a closed hub too
        pointerTimer?.cancel()
        let (delay, event) = isInside ? (delays.rest, NotchEvent.pointerRested) : (delays.leave, .pointerLeft)
        pointerTimer = Task { [weak self] in
            try? await Task.sleep(for: delay)
            if !Task.isCancelled { self?.handle(event) }
        }
    }

    /// The mouse went down anywhere on the Mac, in screen coordinates. What the pointer has opened stays once something in it is clicked:
    /// a page that was asked for must not go away with the pointer.
    func clicked(at point: CGPoint) {
        if model.mode.isOpen { handle(drawnFrame.contains(point) ? .clicked : .clickedElsewhere) }
    }

    func handle(_ event: NotchEvent) {
        // Somebody is there, whatever the displays have said.
        if event == .clicked || event == .pointerRested, !model.isAwake { model.isAwake = true }
        let old = model.mode, new = NotchModeReducer.reduce(old, event)
        guard new != old else { return }
        if new.isOpen, !old.isOpen { refreshSwitches() } // VoiceOver opens it without a pointer
        if new.isOpen != old.isOpen { window?.fit(to: model.layout.windowFrame(isOpen: new.isOpen)) }
        if old.overview == .closed, new.overview != .closed { model.visit = model.visit.next }
        model.mode = new
        onChange(old, new)
    }

    private func refreshSwitches() { switches.forEach { $0.refresh() } }

    private var drawnFrame: CGRect {
        let top = model.layout.top, size = model.drawnSize
        return CGRect(x: top.x - size.width / 2, y: top.y - size.height, width: size.width, height: size.height)
    }
}
