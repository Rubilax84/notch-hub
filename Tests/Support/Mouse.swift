import AppKit

/// A made-up mouse for a window far from the real displays. There is one for all tests, as a Mac has one: while a button is held down in one
/// window, SwiftUI drops a click in another, and suites run beside each other. So a click waits until no other is under way.
@MainActor
public enum Mouse {
    private static var isTaken = false
    private static var waiting: [CheckedContinuation<Void, Never>] = []

    /// Down and up at one place of the screen, and what happens `meanwhile`.
    public static func click(at point: CGPoint, in panel: NSPanel, meanwhile: () async throws -> Void = {}) async throws {
        await take()
        defer { give() }
        send(.leftMouseDown, at: point, in: panel)
        do {
            try await Task.sleep(for: .milliseconds(60))
            try await meanwhile()
        } catch {
            send(.leftMouseUp, at: point, in: panel) // or it would stay down for all that come after
            throw error
        }
        send(.leftMouseUp, at: point, in: panel)
        try await Task.sleep(for: .milliseconds(60))
    }

    private static func send(_ type: NSEvent.EventType, at point: CGPoint, in panel: NSPanel) {
        let event = NSEvent.mouseEvent(
            with: type, location: panel.convertPoint(fromScreen: point), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
        )
        event.map(panel.sendEvent)
    }

    private static func take() async {
        guard isTaken else { isTaken = true; return }
        await withCheckedContinuation { waiting.append($0) }
    }

    /// To the one that has waited longest.
    private static func give() {
        if waiting.isEmpty { isTaken = false } else { waiting.removeFirst().resume() }
    }
}
