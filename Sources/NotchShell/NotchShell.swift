import AppKit
import SwiftUI

/// The hub on every display. Knows how it looks and where it stands, not what it shows.
@MainActor
public final class NotchShell<Content: View> {
    /// Whom the shell tells what the user does.
    private struct Listener {
        let room: (Bool) -> Void
        let opened: () -> Void
        let closed: () -> Void
        let words: (_ note: String, _ visit: HubVisit) -> Bool
    }

    private let commands: [MenuCommand]
    private let listener: Listener
    private var hasRoom = false
    /// When the hub shows itself on displays without a notch.
    public var capsule = CapsuleRule.whenBusy { didSet { if capsule != oldValue { arrange() } } }
    /// Whether the hub lights up for what happens. Without it nothing is drawn around the surfaces: they say it in words and symbols alone.
    public var lightsUp = true {
        didSet {
            guard lightsUp != oldValue else { return }
            if !lightsUp { surfaces.values.forEach { $0.light.end() } }
            arrangeAll()
        }
    }
    private let content: (_ page: HubPage, _ dismiss: @escaping () -> Void) -> Content
    private let surroundings: Surroundings
    private var signal: HubSignal
    private var novelty: Novelty
    private(set) var surfaces: [Screen.ID: SurfaceController] = [:]
    private var isArranging = false
    private let watch = DesktopWatch()

    /// `commands` stand in the menu of the hub. `onRoom` tells whether any display could show it now; until it does, none can. `onOpen` tells that the user has opened the overview on a display, and `onClose` tells that they have looked at it and it is closed again.
    /// `onWords` is given the id of the note whose words were clicked. It opens what they are about and tells that it did, or leaves it to the hub, which opens with this visit.
    /// `novelty` knows what was told before this start.
    public convenience init(
        signal: HubSignal, commands: [MenuCommand] = [], novelty: Novelty = Novelty(), onRoom: @escaping (Bool) -> Void = { _ in }, onOpen: @escaping () -> Void = {}, onClose: @escaping () -> Void,
        onWords: @escaping (_ note: String, _ visit: HubVisit) -> Bool = { _, _ in false }, @ViewBuilder content: @escaping (_ page: HubPage, _ dismiss: @escaping () -> Void) -> Content
    ) {
        self.init(signal: signal, commands: commands, novelty: novelty, surroundings: Surroundings(), onRoom: onRoom, onOpen: onOpen, onClose: onClose, onWords: onWords, content: content)
    }

    init(
        signal: HubSignal, commands: [MenuCommand] = [], novelty: Novelty = Novelty(), surroundings: Surroundings, onRoom: @escaping (Bool) -> Void = { _ in }, onOpen: @escaping () -> Void = {}, onClose: @escaping () -> Void,
        onWords: @escaping (_ note: String, _ visit: HubVisit) -> Bool = { _, _ in false }, @ViewBuilder content: @escaping (_ page: HubPage, _ dismiss: @escaping () -> Void) -> Content
    ) {
        self.signal = signal
        self.commands = commands
        self.novelty = novelty
        self.surroundings = surroundings
        listener = Listener(room: onRoom, opened: onOpen, closed: onClose, words: onWords)
        self.content = content
    }

    public func start() {
        watch.start(onChange: { [weak self] in self?.arrangeAll() }, onSleep: { [weak self] in self?.displaysChanged(areAwake: $0) }, onClick: { [weak self] in self?.clicked() })
        arrangeAll()
    }

    public func show(_ signal: HubSignal) {
        guard signal != self.signal else { return }
        let isNew = signal.attention.map { $0.id != self.signal.attention?.id || $0.announcement != self.signal.attention?.announcement } ?? false
        self.signal = signal
        arrange()
        shine()
        glow()
        if isNew, let attention = signal.attention { surroundings.announce(attention.announcement) }
    }

    /// What the surfaces are told: with no light, nothing of what it would be for.
    private var shown: HubSignal {
        var shown = signal
        if !lightsUp { (shown.happenings, shown.glow) = ([], nil) }
        return shown
    }

    /// One light for all that is new, on every display. Whoever has the hub open sees it there. What came while there was no light is not made up for later.
    private func shine() {
        guard let new = novelty.take(signal.happenings, isSeen: surfaces.values.contains { $0.model.mode.isOpen }), lightsUp else { return }
        surfaces.values.forEach { $0.shine(for: new, isStill: surroundings.reducesMotion()) }
    }

    /// What lasts, on every display that is not the one where the user has the hub open: there is nothing to call them for.
    private func glow() {
        if !surfaces.values.contains(where: { $0.model.mode.isOpen }) { surfaces.values.forEach { $0.glow(isStill: surroundings.reducesMotion()) } }
    }

    private func arrangeAll() {
        arrange()
        glow()
    }

    func displaysChanged(areAwake: Bool) { surfaces.values.forEach { $0.model.isAwake = areAwake } }

    private func modeChanged(from old: NotchMode, to new: NotchMode) {
        if old.overview == .closed, new.overview != .closed { listener.opened() }
        if old.overview != .closed, new.overview == .closed { listener.closed() }
        if new.isOpen { surfaces.values.forEach { $0.light.end() } } else { arrangeAll() }
    }

    private func tellRoom(_ hasRoom: Bool) {
        guard hasRoom != self.hasRoom else { return }
        self.hasRoom = hasRoom
        listener.room(hasRoom)
    }

    func arrange() {
        // A surface that closes while it is being arranged has its place already.
        guard !isArranging else { return }
        isArranging = true
        defer { isArranging = false }
        let screens = surroundings.screens()
        tellRoom(PlacementPolicy.hasRoom(on: screens, capsule: capsule))
        let current = surfaces.first { $0.value.model.mode.isAttending }?.key
        let placement = PlacementPolicy.place(on: screens, signal: signal, capsule: capsule, pointer: surroundings.pointer(), current: current)
        for (id, surface) in surfaces where placement.surfaces[id] == nil {
            // An overview is never taken away from someone reading it; closing it brings us back here.
            if surface.model.mode.overview != .closed, screens.contains(where: { $0.id == id }) {
                surface.handle(.released)
            } else {
                surface.remove()
                surfaces[id] = nil
            }
        }
        let signal = shown
        for screen in screens {
            guard let surface = placement.surfaces[screen.id] else { continue }
            let controller = surfaces[screen.id] ?? SurfaceController(
                screen: screen, surface: surface, signal: signal, commands: commands,
                onChange: { [weak self] in self?.modeChanged(from: $0, to: $1) }, onWords: listener.words, content: content
            )
            surfaces[screen.id] = controller
            controller.update(screen: screen, surface: surface, signal: signal)
            controller.handle(placement.attention == screen.id ? .called : .released)
        }
    }

    private func clicked() {
        surfaces.values.forEach { $0.clicked(at: surroundings.pointer()) }
    }
}
