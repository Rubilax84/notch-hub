import AppKit
import SwiftUI

/// The hub on every display. Knows how it looks and where it stands, not what it shows.
@MainActor
public final class NotchShell<Content: View> {
    private let title: String
    private let onClose: () -> Void
    private let content: (_ dismiss: @escaping () -> Void) -> Content
    private var signal: HubSignal
    private var surfaces: [Screen.ID: SurfaceController] = [:]
    private var observers: [any NSObjectProtocol] = []
    private var clickMonitors: [Any] = []

    public init(
        title: String, signal: HubSignal, onClose: @escaping () -> Void,
        @ViewBuilder content: @escaping (_ dismiss: @escaping () -> Void) -> Content
    ) {
        self.title = title
        self.signal = signal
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
        }
        watchClicks()
        arrange()
    }

    public func show(_ signal: HubSignal) {
        guard signal != self.signal else { return }
        self.signal = signal
        arrange()
    }

    private func closed() {
        onClose()
        arrange()
    }

    private func arrange() {
        let windows = CoveredDisplays.ordinaryWindows()
        let screens = NSScreen.screens.compactMap { Screen($0, windows: windows) }
        let placement = PlacementPolicy.place(on: screens, state: signal.state)
        for (id, surface) in surfaces where placement[id] == nil {
            // Never taken away from someone reading it; closing it brings us back here.
            if surface.model.mode.isOpen, screens.contains(where: { $0.id == id }) { continue }
            surface.remove()
            surfaces[id] = nil
        }
        for screen in screens {
            guard let surface = placement[screen.id] else { continue }
            if let existing = surfaces[screen.id] {
                existing.update(screen: screen, surface: surface, signal: signal)
            } else {
                surfaces[screen.id] = SurfaceController(
                    screen: screen, surface: surface, signal: signal, title: title,
                    onClose: { [weak self] in self?.closed() }, content: content
                )
            }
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
        surfaces.values.forEach { $0.clicked(at: NSEvent.mouseLocation) }
    }
}

extension Screen {
    @MainActor
    init?(_ screen: NSScreen, windows: [CGRect]) {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
        var notch: CGSize?
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea, screen.safeAreaInsets.top > 0 {
            notch = CGSize(width: right.minX - left.maxX, height: screen.safeAreaInsets.top)
        }
        let id = number.uint32Value
        self.init(id: id, frame: screen.frame, notch: notch, isCovered: CoveredDisplays.isCovered(CGDisplayBounds(id), by: windows))
    }
}
