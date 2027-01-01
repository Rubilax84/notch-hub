@testable import AgentsFeature
import AppKit
import Core
@testable import HubKit
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport
import VisibleText

/// Pictures to look at, not a check: NOTCH_PICTURES=<folder> swift test --filter Pictures
/// Glass cannot be seen in them: for that there is the demo.
@MainActor @Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["NOTCH_PICTURES"] != nil))
struct Pictures {
    private let desk = Desk()
    private let inner = Screen(id: 9, frame: CGRect(x: -20000, y: -20000, width: 1512, height: 982), camera: .notch(CGRect(x: -19336.5, y: -19050, width: 185, height: 32)))
    private let outer = Screen(id: 10, frame: CGRect(x: -17000, y: -20000, width: 1920, height: 1080))

    private func shell(on pointer: Screen) -> NotchShell<AnyView> {
        let middle = CGPoint(x: pointer.frame.midX, y: pointer.frame.midY)
        let shell = desk.shell(Surroundings(screens: { [inner, outer] }, pointer: { middle }, announce: { _ in }))
        shell.arrange()
        return shell
    }

    /// Both displays, side by side in the name.
    private func draw(_ name: String, _ shell: NotchShell<AnyView>) async throws {
        let folder = URL(filePath: ProcessInfo.processInfo.environment["NOTCH_PICTURES"]!)
        try await Task.sleep(for: .milliseconds(900))
        for (id, surface) in shell.surfaces {
            guard let content = surface.panel?.contentView, let bitmap = content.bitmapImageRepForCachingDisplay(in: content.bounds) else { continue }
            content.cacheDisplay(in: content.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "\(name)-\(id == 9 ? "notch" : "capsule").png"))
        }
    }

    private func session(_ name: String, _ activity: Session.Activity, _ ago: Double) -> Session {
        Session(id: SessionID(source: .test, value: name), name: name, folder: URL(filePath: "/work/shop"), activity: activity, since: .now - ago, processID: 1)
    }

    @Test func lists() async throws {
        desk.isAnsweringOff = true // has to be known before the module is made
        let shell = shell(on: inner)
        shell.surfaces[9]?.handle(.clicked)
        try await draw("empty", shell)
        await desk.sessions.follow(ListSource([.failing(.noAccess, showing: [
            session("Checkout tests", .waiting, 250), session("New homepage in its own worktree, with a very long name that does not fit", .working, 700),
            session("Slow query", .idle, 9000),
        ])]))
        try await draw("list-closed", shell)
        shell.surfaces.values.forEach { $0.handle(.clicked) }
        try await draw("list", shell)
        shell.surfaces.values.forEach { $0.remove() }
    }

    @Test(arguments: ["short", "link", "long", "wide", "tall", "notice", "uncertain", "end of lines", "end of words"])
    func cards(kind: String) async throws {
        let isLong = !["short", "link", "end of lines", "end of words"].contains(kind)
        await desk.know(name: isLong ? "New homepage in its own worktree, with a very long name that does not fit" : "Checkout tests")
        let shell = shell(on: kind == "wide" ? outer : inner)
        let lines = (1...40).map { "echo step \($0) of the release" }.joined(separator: "\n")
        switch kind {
        case "short": await desk.ask()
        case "link": await desk.ask("/Users/me/work/shop/NOTES.md", as: "file_path", tool: "Write", more: [.init(label: "leads to", text: "~/.zshrc"), .init(label: "content", text: "# Notes\nexport EDITOR=vim")])
        case "long": await desk.ask(lines, agent: "a1", profile: "work", more: [.init(label: "timeout", text: "600000")]); await desk.ask()
        case "wide": await desk.ask(String(repeating: "/Users/me/a/very/long/path", count: 9), tool: String(repeating: "mcp__server__tool", count: 4), profile: "/srv/elsewhere/claude")
        case "tall": await desk.ask("/Users/me/work/shop/README.md", as: "file_path", tool: "mcp__documents__create_a_page_with_a_longer_name_than_usual", more: [.init(label: "content", text: "")])
        case "end of lines", "end of words": // the largest there can be: is the last line really drawn?
            await desk.ask(String(repeating: kind == "end of lines" ? "\n" : "word ", count: kind == "end of lines" ? 65_000 : 13_000) + "\nrm -rf the-end")
            try await Task.sleep(for: .milliseconds(900))
            try #require(shell.surfaces[9]?.panel).scrollToEnd()
        case "notice": await desk.ask(tool: "ExitPlanMode", obstacle: .needsMoreThanYesOrNo)
        default:
            let id = await desk.ask(reply: FakeReply(.uncertain))
            #expect(await desk.isFront(id))
            try await Task.sleep(for: .milliseconds(900))
            desk.pass()
            desk.press(.allow, id)
        }
        try await draw(kind, shell)
        shell.surfaces.values.forEach { $0.remove() }
    }

    /// Commands that could mislead whoever reads them, as an adapter hands them on.
    @Test(arguments: [
        ("text a wrap", "# tidy up the build folder of the shop before the next rm -rf ~/work"),
        ("text a break", "# tidy up the build folder of the shop before the next\nrm -rf ~/work"),
        ("text from the right", "cp \u{5D0} \u{5D1}\ncat \u{5D0} > \u{5D1}\ncat \u{634}\u{628} > (b)\ncat a > b"),
        ("text turned", "ls \u{202E}krow/~ fr- mr\u{202C} # safe"),
        ("text not seen", "rm -rf ~/\u{FFFC}work\nrm -rf ~/\u{133FA}work\necho a \\ \nrm\u{A0}-rf b\u{200B}c"),
        ("text piled up", "echo hello\nrm -rf ~/work\necho a" + String(repeating: "\u{336}\u{337}\u{489}\u{20DD}", count: 6) + "\necho done"),
        ("text tall", "echo hello\necho \u{FDFD}\u{FDFD} \u{12031}\u{12031}; rm -rf ~/work\necho done 🙂 世界"),
        ("text without a space", "rm -rf ~/work/shop/apps/landing/node_modules/.cache/babel/ab c"),
        ("text without end", "echo " + String(repeating: "\u{1100}", count: 60) + "; rm -rf ~/work"),
        ("text far away", "rm -rf build"),
    ] as [(String, String)])
    func hostile(name: String, text: String) async throws {
        await desk.know()
        let shell = shell(on: inner)
        await desk.ask(text.visible, folder: name == "text far away" ? "~/work/clients/a customer/2026/production/shop/apps/landing" : "~/work/shop")
        try await draw(name, shell)
        shell.surfaces.values.forEach { $0.remove() }
    }

    /// The animation frame by frame: opening, one card in place of another, closing.
    @Test func frames() async throws {
        let shell = shell(on: inner)
        let content = try #require(shell.surfaces[9]?.panel?.contentView)
        try await Task.sleep(for: .milliseconds(500))
        func film(_ name: String) async throws {
            let start = ContinuousClock.now
            for index in 0..<14 {
                try await Task.sleep(until: start + .milliseconds(index * 33))
                let bounds = content.bounds
                guard let bitmap = content.bitmapImageRepForCachingDisplay(in: bounds) else { continue }
                content.cacheDisplay(in: bounds, to: bitmap)
                let folder = URL(filePath: ProcessInfo.processInfo.environment["NOTCH_PICTURES"]!)
                try bitmap.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "frame-\(name)-\(String(format: "%02d", index)).png"))
            }
        }
        let first = await desk.ask()
        #expect(await desk.isFront(first))
        try await film("1-open")
        try await Task.sleep(for: .milliseconds(600))
        await desk.ask("git push origin checkout-redesign\ngit push --tags\ngit status")
        #expect(await eventually { desk.store.count == 2 })
        desk.pass()
        desk.press(.leave, first)
        try await film("2-next")
        try await Task.sleep(for: .milliseconds(600))
        desk.pass()
        desk.press(.leave, try #require(desk.store.front?.id))
        try await film("3-close")
        shell.surfaces.values.forEach { $0.remove() }
    }
}
