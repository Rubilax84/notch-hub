@testable import AgentsFeature
import AppKit
import Core
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

/// Plays the hub on the real displays, to be recorded: NOTCH_DEMO=1 swift test --filter Demo
/// The requests are made up, and no socket is opened. With a folder in place of the 1 it also keeps a still of each scene there,
/// of its own window only: whatever else is on the screen is nobody's business.
@MainActor @Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["NOTCH_DEMO"] != nil))
struct Demo {
    private let desk = Desk()
    private let began = ContinuousClock.now
    private let script = """
        #!/bin/zsh
        set -euo pipefail
        for size in 16 32 64 128 256 512; do
          sips -z $size $size artwork/icon.png --out "build/icon-$size.png"
        done
        npm run build -- --mode production
        npm run test -- --reporter dot
        tar -czf build/site.tar.gz --exclude '*.map' dist
        shasum -a 256 build/site.tar.gz > build/site.tar.gz.sha256
        rsync --archive --delete --compress dist/ preview@staging.example.com:/srv/preview/checkout-redesign/
        ssh preview@staging.example.com 'systemctl --user restart preview'
        curl --fail --silent https://staging.example.com/health
        rm -rf build/tmp
        """

    /// When each scene begins, to find it in the recording.
    private func scene(_ name: String, _ shell: NotchShell<AnyView>, holds time: Double) async throws {
        print("DEMO \(name) \(Double((began.duration(to: .now) / .milliseconds(10)).rounded()) / 100)")
        try await Task.sleep(for: .seconds(time))
        guard let folder = ProcessInfo.processInfo.environment["NOTCH_DEMO"], folder.hasPrefix("/"),
              let panel = shell.surfaces.values.first(where: { $0.model.surface.housing != nil })?.panel else { return }
        let camera = Process()
        camera.executableURL = URL(filePath: "/usr/sbin/screencapture")
        camera.arguments = ["-x", "-o", "-l\(panel.windowNumber)", "\(folder)/\(name.replacing(" ", with: "-")).png"]
        try camera.run()
        while camera.isRunning { try await Task.sleep(for: .milliseconds(10)) }
    }

    /// On the real displays, with the pointer said to be on the one with a notch.
    private func start() async -> NotchShell<AnyView> {
        await desk.know()
        let screens = NSScreen.screens.compactMap { Screen($0, windows: []) }
        let main = screens.first { $0.camera != nil } ?? screens[0]
        let pointer = CGPoint(x: main.frame.midX, y: main.frame.midY)
        let shell = desk.shell(Surroundings(screens: { screens }, pointer: { pointer }, announce: { _ in }))
        shell.arrange()
        return shell
    }

    private func press(_ action: CardAction) {
        guard let front = desk.store.front else { return }
        desk.pass()
        desk.press(action, front.id)
    }

    @Test func cards() async throws {
        let shell = await start()
        try await scene("closed", shell, holds: 1)

        await desk.ask()
        try await scene("short", shell, holds: 2)
        press(.allow)
        try await scene("short closes", shell, holds: 1.2)

        await desk.ask(script, agent: "a1", profile: "work", more: [.init(label: "description", text: "\"Publish the preview\""), .init(label: "timeout", text: "600000")])
        try await scene("long", shell, holds: 2)
        for _ in 0..<12 where !desk.store.isRead {
            let panel = try #require(shell.surfaces.values.first { $0.model.mode.isAttending }?.panel)
            AccessibleTree(panel).button("More Below")?.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
            try await Task.sleep(for: .milliseconds(700))
        }
        #expect(desk.store.isRead, "the animated scrolling does not get to the end")
        try await scene("long at its end", shell, holds: 1)
        press(.allow)
        try await scene("long closes", shell, holds: 1)

        await desk.ask("git push origin checkout-redesign")
        await desk.ask("/Users/me/work/shop/README.md", as: "file_path", tool: "Write", more: [.init(label: "content", text: "# Shop\n\nHow to run the checkout tests.")])
        await desk.ask("npm install", session: "another")
        try await scene("queue of three", shell, holds: 1.8)
        press(.deny)
        try await scene("queue second", shell, holds: 1.5)
        press(.allow)
        try await scene("queue third", shell, holds: 1.5)
        press(.leave)
        try await scene("queue closes", shell, holds: 1)

        await desk.ask(tool: "ExitPlanMode", obstacle: .needsMoreThanYesOrNo)
        try await scene("notice", shell, holds: 2)
        press(.leave)
        try await scene("notice closes", shell, holds: 1)

        await desk.ask(reply: FakeReply(.uncertain))
        try await scene("uncertain before", shell, holds: 1)
        press(.allow)
        try await scene("uncertain", shell, holds: 1.5)
        press(.leave)
        try await scene("uncertain closes", shell, holds: 1)
        shell.surfaces.values.forEach { $0.remove() }
        try await scene("end", shell, holds: 0.3)
    }

    @Test func list() async throws {
        let kinds: [(String, Session.Activity)] = [("Checkout tests", .waiting), ("New homepage", .working), ("Release notes", .idle)]
        let sessions = kinds.map { name, activity in
            Session(id: SessionID(source: .test, value: name), name: name, folder: URL(filePath: "/work/shop"), activity: activity, since: .now - 700, processID: 1)
        }
        let shell = await start()
        await desk.sessions.follow(ListSource([.failing(.noAccess, showing: sessions)]))
        desk.isAnsweringOff = true
        let surfaces = shell.surfaces.values
        try await scene("list closed", shell, holds: 1)
        surfaces.forEach { $0.handle(.clicked) }
        try await scene("list", shell, holds: 1.2)
        surfaces.forEach { $0.handle(.dismissed) }
        try await scene("list closes", shell, holds: 0.9)
        surfaces.forEach { $0.handle(.clicked) }
        try await scene("list turned back halfway", shell, holds: 0.18)
        surfaces.forEach { $0.handle(.dismissed) }
        try await scene("list closes again", shell, holds: 1)
        surfaces.forEach { $0.handle(.clicked) }
        try await scene("list before a request", shell, holds: 1)
        await desk.ask()
        try await scene("request over the list", shell, holds: 1.5)
        press(.deny)
        try await scene("list again", shell, holds: 1.2)
        surfaces.forEach { $0.handle(.dismissed) }
        try await scene("list end", shell, holds: 1)
        surfaces.forEach { $0.remove() }
    }
}
