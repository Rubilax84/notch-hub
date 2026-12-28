import AppKit
import SwiftUI

/// The hub on every display. Knows how it looks and where it stands, not what it shows.
@MainActor
public final class NotchShell<Content: View> {
    private let switches: [any MenuSwitch]
    private let onClose: () -> Void
    private let content: (_ page: HubPage, _ dismiss: @escaping () -> Void) -> Content
    private let surroundings: Surroundings
    private var signal: HubSignal
    private(set) var surfaces: [Screen.ID: SurfaceController] = [:]
    private var isArranging = false
    private var observers: [any NSObjectProtocol] = []
    private var clickMonitors: [Any] = []

    /// `switches` stand in the menu of the hub. `onClose` tells that the user has looked at the overview and it is closed again.
    public convenience init(
        signal: HubSignal, switches: [any MenuSwitch] = [], onClose: @escaping () -> Void,
        @ViewBuilder content: @escaping (_ page: HubPage, _ dismiss: @escaping () -> Void) -> Content
    ) {
        self.init(signal: signal, switches: switches, surroundings: Surroundings(), onClose: onClose, content: content)
    }

    init(
        signal: HubSignal, switches: [any MenuSwitch] = [], surroundings: Surroundings, onClose: @escaping () -> Void,
        @ViewBuilder content: @escaping (_ page: HubPage, _ dismiss: @escaping () -> Void) -> Content
    ) {
        self.signal = signal
        self.switches = switches
        self.surroundings = surroundings
        self.onClose = onClose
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
        if !old.isOpen, new.isOpen { switches.forEach { $0.refresh() } } // no menu can be reached sooner
        if old.overview != .closed, new.overview == .closed { onClose() }
        if !new.isOpen { arrange() }
    }

    func arrange() {
        // A surface that closes while it is being arranged has its place already.
        guard !isArranging else { return }
        isArranging = true
        defer { isArranging = false }
        let screens = surroundings.screens()
        let current = surfaces.first { $0.value.model.mode.isAttending }?.key
        let placement = PlacementPolicy.place(on: screens, signal: signal, pointer: surroundings.pointer(), current: current)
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
                screen: screen, surface: surface, signal: signal, switches: switches,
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
