import AppKit
import SwiftUI

/// The hub on every display. Knows how it looks and where it stands, not what it shows.
@MainActor
public final class NotchShell<Content: View> {
    private let commands: [MenuCommand]
    private let onOpen: () -> Void
    private let onClose: () -> Void
    private let onRoom: (Bool) -> Void
    private var hasRoom = false
    /// When the hub shows itself on displays without a notch.
    public var capsule = CapsuleRule.whenBusy { didSet { if capsule != oldValue { arrange() } } }
    private let content: (_ page: HubPage, _ dismiss: @escaping () -> Void) -> Content
    private let surroundings: Surroundings
    private var signal: HubSignal
    private(set) var surfaces: [Screen.ID: SurfaceController] = [:]
    private var isArranging = false
    private var observers: [any NSObjectProtocol] = []
    private var clickMonitors: [Any] = []

    /// `commands` stand in the menu of the hub. `onRoom` tells whether any display could show it now; until it does, none can. `onOpen` tells that the user has opened the overview on a display, and `onClose` tells that they have looked at it and it is closed again.
    public convenience init(
        signal: HubSignal, commands: [MenuCommand] = [], onRoom: @escaping (Bool) -> Void = { _ in }, onOpen: @escaping () -> Void = {}, onClose: @escaping () -> Void,
        @ViewBuilder content: @escaping (_ page: HubPage, _ dismiss: @escaping () -> Void) -> Content
    ) {
        self.init(signal: signal, commands: commands, surroundings: Surroundings(), onRoom: onRoom, onOpen: onOpen, onClose: onClose, content: content)
    }

    init(
        signal: HubSignal, commands: [MenuCommand] = [], surroundings: Surroundings, onRoom: @escaping (Bool) -> Void = { _ in }, onOpen: @escaping () -> Void = {}, onClose: @escaping () -> Void,
        @ViewBuilder content: @escaping (_ page: HubPage, _ dismiss: @escaping () -> Void) -> Content
    ) {
        self.signal = signal
        self.commands = commands
        self.surroundings = surroundings
        self.onOpen = onOpen
        self.onClose = onClose
        self.onRoom = onRoom
        self.content = content
    }

    public func start() {
        let workspace = NSWorkspace.shared.notificationCenter
        observers = [
            (NotificationCenter.default, NSApplication.didChangeScreenParametersNotification),
            (workspace, NSWorkspace.activeSpaceDidChangeNotification), // full screen has a space of its own
            (workspace, NSWorkspace.didActivateApplicationNotification),
        ].map { center, name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.arrange() }
            }
        } + [(NSWorkspace.screensDidSleepNotification, false), (NSWorkspace.screensDidWakeNotification, true)].map { name, areAwake in
            workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.displaysChanged(areAwake: areAwake) }
            }
        }
        watchClicks()
        arrange()
    }

    public func show(_ signal: HubSignal) {
        guard signal != self.signal else { return }
        let isNew = signal.attention.map { $0.id != self.signal.attention?.id || $0.announcement != self.signal.attention?.announcement } ?? false
        self.signal = signal
        arrange()
        if isNew, let attention = signal.attention { surroundings.announce(attention.announcement) }
    }

    func displaysChanged(areAwake: Bool) { surfaces.values.forEach { $0.model.isAwake = areAwake } }

    private func modeChanged(from old: NotchMode, to new: NotchMode) {
        if old.overview == .closed, new.overview != .closed { onOpen() }
        if old.overview != .closed, new.overview == .closed { onClose() }
        if !new.isOpen { arrange() }
    }

    private func tellRoom(_ hasRoom: Bool) {
        guard hasRoom != self.hasRoom else { return }
        self.hasRoom = hasRoom
        onRoom(hasRoom)
    }

    func arrange() {
        // A surface that closes while it is being arranged has its place already.
        guard !isArranging else { return }
        isArranging = true
        defer { isArranging = false }
        let screens = surroundings.screens()
        tellRoom(PlacementPolicy.hasRoom(on: screens))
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
        for screen in screens {
            guard let surface = placement.surfaces[screen.id] else { continue }
            let controller = surfaces[screen.id] ?? SurfaceController(
                screen: screen, surface: surface, signal: signal, commands: commands,
                onChange: { [weak self] in self?.modeChanged(from: $0, to: $1) }, content: content
            )
            surfaces[screen.id] = controller
            controller.update(screen: screen, surface: surface, signal: signal)
            controller.handle(placement.attention == screen.id ? .called : .released)
        }
    }

    /// Clicks in other apps come from the global monitor, clicks in our own windows from the local one.
    private func watchClicks() {
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        let global = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
            MainActor.assumeIsolated { self?.clicked() }
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak self] event in
            MainActor.assumeIsolated { self?.clicked() }
            return event
        }
        clickMonitors = [global, local].compactMap { $0 }
    }

    private func clicked() {
        surfaces.values.forEach { $0.clicked(at: surroundings.pointer()) }
    }
}
