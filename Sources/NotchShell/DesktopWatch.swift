import AppKit

/// Listens to what happens on the Mac around the hub: other displays or Spaces, another app in front, displays that sleep, and clicks anywhere.
@MainActor
final class DesktopWatch {
    private var observers: [any NSObjectProtocol] = []
    private var clickMonitors: [Any] = []

    func start(onChange: @escaping @MainActor () -> Void, onSleep: @escaping @MainActor (_ areAwake: Bool) -> Void, onClick: @escaping @MainActor () -> Void) {
        let workspace = NSWorkspace.shared.notificationCenter
        observers = [
            (NotificationCenter.default, NSApplication.didChangeScreenParametersNotification),
            (workspace, NSWorkspace.activeSpaceDidChangeNotification), // full screen has a space of its own
            (workspace, NSWorkspace.didActivateApplicationNotification),
        ].map { center, name in
            center.addObserver(forName: name, object: nil, queue: .main) { _ in MainActor.assumeIsolated { onChange() } }
        } + [(NSWorkspace.screensDidSleepNotification, false), (NSWorkspace.screensDidWakeNotification, true)].map { name, areAwake in
            workspace.addObserver(forName: name, object: nil, queue: .main) { _ in MainActor.assumeIsolated { onSleep(areAwake) } }
        }
        // Clicks in other apps come from the global monitor, clicks in our own windows from the local one.
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        let global = NSEvent.addGlobalMonitorForEvents(matching: clicks) { _ in MainActor.assumeIsolated { onClick() } }
        let local = NSEvent.addLocalMonitorForEvents(matching: clicks) { event in
            MainActor.assumeIsolated { onClick() }
            return event
        }
        clickMonitors = [global, local].compactMap { $0 }
    }
}
