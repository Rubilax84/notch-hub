@testable import AgentsFeature
import AppKit
import Core
@testable import NotchShell
import SwiftUI
import Testing

/// Opens and closes the hub on the real displays, to be recorded: NOTCH_DEMO=1 swift test --filter Demo
@MainActor
struct Demo {
    private struct Source: SessionSource {
        func snapshots() -> AsyncStream<[Session]> {
            AsyncStream { continuation in
                let kinds: [(String, Session.Activity)] = [("Checkout tests", .waiting), ("New homepage", .working), ("Release notes", .idle)]
                continuation.yield(kinds.map { Session(id: $0.0, name: $0.0, folder: URL(filePath: "/work/shop"), activity: $0.1, since: .now - 700, processID: 1) })
                continuation.finish()
            }
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["NOTCH_DEMO"] != nil))
    func play() async throws {
        let store = AgentsStore { _ in }
        await store.follow(Source())
        let surfaces = NSScreen.screens.compactMap { Screen($0, windows: []) }.map { screen in
            SurfaceController(screen: screen, surface: screen.notch.map(Surface.notch) ?? .capsule, signal: store.signal, title: "Sessions", onClose: {}) { _ in
                SessionListView(store: store) { _ in }
            }
        }
        try await Task.sleep(for: .seconds(1))
        print("DEMO open")
        surfaces.forEach { $0.handle(.clicked) }
        try await Task.sleep(for: .milliseconds(1200))
        surfaces.forEach { $0.handle(.dismissed) }
        try await Task.sleep(for: .milliseconds(900))
        surfaces.forEach { $0.handle(.clicked) }
        try await Task.sleep(for: .milliseconds(180)) // turned back halfway
        surfaces.forEach { $0.handle(.dismissed) }
        try await Task.sleep(for: .seconds(1))
        surfaces.forEach { $0.remove() }
    }
}
