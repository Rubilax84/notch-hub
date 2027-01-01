import AppKit
import SwiftUI

/// The hub on every display. Knows how it looks and where it stands, not what it shows.
@MainActor
public final class NotchShell<Content: View> {
    private let commands: [MenuCommand]
    private let listener: ShellListener
    private var listeners = HubListeners()
    /// When the hub shows itself on displays without a notch.
    public var capsule = CapsuleRule.whenBusy { didSet { if capsule != oldValue { arrange() } } }
    /// Whether the hub lights up for what happens.
    public var lightsUp: Bool {
        get { lights.isOn }
        set {
            guard newValue != lights.isOn else { return }
            lights.isOn = newValue
            if !newValue { lights.end(on: surfaces.values) }
            arrangeAll()
        }
    }
    private var lights: HubLights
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
        lights = HubLights(isStill: surroundings.reducesMotion)
        listener = ShellListener(room: onRoom, opened: onOpen, closed: onClose, words: onWords)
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
        // Once for all who tell of it: what is new is known from then on.
        let news = novelty.take(signal.happenings, isSeen: surfaces.values.contains { $0.model.mode.isOpen })
        lights.shine(for: news, on: surfaces.values)
        lights.glow(on: surfaces.values)
        audience.forEach { $0.hear(HubNews(new: news.all, signal: signal, isSeen: isLookedAt)) }
        if isNew, let attention = signal.attention { surroundings.announce(attention.announcement) }
    }

    /// All who hear of everything that happens, in the order they have come.
    public var audience: [any HubAudience] { listeners.all }

    /// From now on it hears of everything, until it leaves or is gone. It is told how it stands: nothing of that is new.
    public func join(_ listener: any HubAudience) {
        listeners.add(listener)
        listener.hear(HubNews(new: [], signal: signal, isSeen: true))
    }

    public func leave(_ listener: any HubAudience) { listeners.remove(listener) }

    /// The user has the overview open on a display. A card that has opened by itself is not that.
    public var isLookedAt: Bool { surfaces.values.contains { $0.model.mode.overview != .closed } }

    private func arrangeAll() {
        arrange()
        lights.glow(on: surfaces.values)
    }

    func displaysChanged(areAwake: Bool) { surfaces.values.forEach { $0.model.isAwake = areAwake } }

    private func modeChanged(from old: NotchMode, to new: NotchMode) {
        if old.overview == .closed, new.overview != .closed {
            listener.opened()
            audience.forEach { $0.opened() }
        }
        if old.overview != .closed, new.overview == .closed { listener.closed() }
        if new.isOpen { lights.end(on: surfaces.values) } else { arrangeAll() }
    }

    func arrange() {
        // A surface that closes while it is being arranged has its place already.
        guard !isArranging else { return }
        isArranging = true
        defer { isArranging = false }
        let screens = surroundings.screens()
        listener.tell(hasRoom: PlacementPolicy.hasRoom(on: screens, capsule: capsule))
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
        let signal = lights.shown(signal)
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

    func clicked() {
        let point = surroundings.pointer()
        if surfaces.values.map({ $0.clicked(at: point) }).contains(true) { audience.forEach { $0.clicked() } }
    }
}
