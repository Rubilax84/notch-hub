import AppKit
import SwiftUI

/// The hub on one display: when it opens and closes.
@MainActor
final class SurfaceController {
    struct Delays {
        var pointer = PointerRest.Delays()
        var shrink = Motion.settled
    }

    let model: SurfaceModel
    private let onChange: (_ old: NotchMode, _ new: NotchMode) -> Void
    private let onWords: (_ note: String, _ visit: HubVisit) -> Bool
    private(set) var commands: [MenuCommand] = []
    private var window: SurfaceWindow?
    let light: SurfaceLight
    private var pointer: PointerRest!
    private let overWords: PointerOverWords

    /// `onWords` follows a click on the words, and tells whether what they are about is seen outside of the hub. Else the hub opens, for that visit.
    /// `showHand` makes the pointer a hand over them, and an arrow again.
    init(
        screen: Screen, surface: Surface, signal: HubSignal, commands: [MenuCommand] = [], delays: Delays = Delays(),
        onChange: @escaping (_ old: NotchMode, _ new: NotchMode) -> Void, onWords: @escaping (_ note: String, _ visit: HubVisit) -> Bool = { _, _ in false },
        showHand: @escaping (Bool) -> Void = { PointingHand.shared?.show($0) },
        content: @escaping (_ page: HubPage, _ dismiss: @escaping () -> Void) -> some View
    ) {
        self.onChange = onChange
        self.onWords = onWords
        overWords = PointerOverWords(show: showHand)
        let model = SurfaceModel(signal: signal, surface: surface, place: DisplayPlace(screen))
        self.model = model
        light = SurfaceLight { phase in withAnimation(Motion.edge) { model.light = phase } }
        self.commands = commands.map { command in
            command.staysOpen ? command : MenuCommand(command.title, isThere: command.isThere) { [weak self] in
                self?.handle(.dismissed)
                command.action()
            }
        }
        pointer = PointerRest(delays.pointer) { [weak self] in self?.handle($0) }
        let view = SurfaceView(
            model: model, commands: self.commands,
            touch: SurfaceTouch(
                hover: { [weak self] in self?.pointer(isInside: $0) }, click: { [weak self] in self?.handle(.clicked) },
                words: WordsTouch(hover: { [weak self] in self?.pointer(isOnWords: $0) }, click: { [weak self] in self?.followWords() })
            ),
            content: { [weak self] page in content(page) { self?.handle(.dismissed) } }
        )
        window = SurfaceWindow(content: view, frame: model.layout.windowFrame(isOpen: false), shrinkDelay: delays.shrink)
    }

    var panel: NotchPanel? { window?.panel }

    func remove() {
        pointer.stop()
        overWords.moved(isThere: false)
        light.end()
        window?.remove()
    }

    func update(screen: Screen, surface: Surface, signal: HubSignal) {
        let place = DisplayPlace(screen)
        let layout = SurfaceLayout(surface: surface, signal: signal, floor: screen.frame.minY), frame = layout.windowFrame(isOpen: model.mode.isOpen)
        if layout.closedForm != model.layout.closedForm { light.end() } // it would go on around a form that is no more
        window?.fit(to: frame, atOnce: place != model.place || surface != model.surface)
        if model.place != place { model.place = place }
        if model.surface != surface { model.surface = surface }
        if model.signal != signal { model.signal = signal }
        if signal.telling == nil { overWords.moved(isThere: false) } // they are gone from under the pointer
    }

    func pointer(isInside: Bool) {
        pointer.moved(isInside: isInside)
        if !isInside { overWords.moved(isThere: false) }
    }

    func pointer(isOnWords: Bool) {
        pointer.moved(isOnWords: isOnWords)
        overWords.moved(isThere: isOnWords && !model.mode.isOpen)
    }

    /// The user is to notice that something has happened. Not where nobody can see it, and not over what is open.
    func shine(for happening: Happening, isStill: Bool) {
        guard model.isAwake, !model.mode.isOpen, let panel else { return }
        light.breathe(happening, at: lightPlace, behind: panel, isStill: isStill)
    }

    /// What lasts glows for as long as it does, around the closed surface.
    func glow(isStill: Bool) {
        guard !model.mode.isOpen, let panel else { return }
        light.rest(model.signal.edge, at: lightPlace, behind: panel, isStill: isStill)
    }

    private var lightPlace: LightPlace { LightPlace(shape: model.layout.shape(isOpen: false), form: model.layout.closedForm, top: model.place.frame.maxY) }

    /// A click on the words of the closed surface.
    func followWords() {
        if !model.mode.isOpen, let telling = model.signal.telling, onWords(telling.id, model.visit.next) { return }
        handle(.clicked)
    }

    /// The mouse went down anywhere on the Mac, in screen coordinates. What the pointer has opened stays once something in it is clicked:
    /// a page that was asked for must not go away with the pointer. Tells whether it was in what is open here.
    @discardableResult
    func clicked(at point: CGPoint) -> Bool {
        guard model.mode.isOpen else { return false }
        let isInside = drawnFrame.contains(point)
        handle(isInside ? .clicked : .clickedElsewhere)
        return isInside
    }

    func handle(_ event: NotchEvent) {
        // Somebody is there, whatever the displays have said.
        if event == .clicked || event == .pointerRested, !model.isAwake { model.isAwake = true }
        let old = model.mode, new = NotchModeReducer.reduce(old, event)
        guard new != old else { return }
        if new.isOpen {
            light.end()
            overWords.moved(isThere: false)
        }
        if new.isOpen != old.isOpen { window?.fit(to: model.layout.windowFrame(isOpen: new.isOpen)) }
        if old.overview == .closed, new.overview != .closed { model.visit = model.visit.next }
        model.mode = new
        onChange(old, new)
    }

    private var drawnFrame: CGRect {
        let top = model.layout.top, size = model.drawnSize
        return CGRect(x: top.x - size.width / 2, y: top.y - size.height, width: size.width, height: size.height)
    }
}
