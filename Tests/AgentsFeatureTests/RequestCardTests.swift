@testable import AgentsFeature
import AppKit
import Core
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

/// The card in the real shell and window, on a display that is not there.
/// One after the other: they measure time, and what is drawn in it.
@MainActor @Suite(.serialized, .timeLimit(.minutes(1)))
struct RequestCardTests {
    private final class World {
        var screens = [Screen(id: 9, frame: CGRect(x: -20000, y: -20000, width: 1512, height: 982), camera: .notch(RequestCardTests.notch))]
    }
    private nonisolated static let notch = CGRect(x: -19336.5, y: -19050, width: 185, height: 32)
    private let world = World()
    private let desk = Desk()
    private var screen: Screen { world.screens[0] }
    private let long = (1...60).map { "echo step \($0)" }.joined(separator: "\n")

    private func shell(reduceMotion: Bool = false, open: @escaping (Session) -> Bool = { _ in true }) -> NotchShell<AnyView> {
        let centre = CGPoint(x: screen.frame.midX, y: screen.frame.midY)
        let shell = desk.shell(Surroundings(screens: { [world] in world.screens }, pointer: { centre }, announce: { _ in }), reduceMotion: reduceMotion, open: open)
        shell.arrange()
        return shell
    }

    private func panel(_ shell: NotchShell<AnyView>, _ id: Screen.ID = 9) throws -> NotchPanel { try #require(shell.surfaces[id]?.panel) }
    private func settle() async throws { try await Task.sleep(for: .milliseconds(900)) }

    private func end(_ shell: NotchShell<AnyView>) { shell.surfaces.values.forEach { $0.remove() } }

    private func button(_ title: String, in panel: NSPanel) -> NSObject? { AccessibleTree(panel).button(title) }
    private func isOn(_ title: String, in panel: NSPanel) -> Bool? { button(title, in: panel)?.value(forKey: "accessibilityEnabled") as? Bool }

    private func mouse(_ type: NSEvent.EventType, at point: CGPoint, in panel: NSPanel) {
        let event = NSEvent.mouseEvent(
            with: type, location: panel.convertPoint(fromScreen: point), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
        )
        event.map(panel.sendEvent)
    }

    private func middle(of title: String, in panel: NSPanel) throws -> CGPoint {
        let element = try #require(button(title, in: panel), "no button \(title)")
        let frame = try #require(element.value(forKey: "accessibilityFrame") as? NSValue).rectValue
        return CGPoint(x: frame.midX, y: frame.midY)
    }

    private func click(_ title: String, in panel: NSPanel) async throws {
        _ = await eventually { button(title, in: panel) != nil }
        let point = try middle(of: title, in: panel)
        mouse(.leftMouseDown, at: point, in: panel)
        try await Task.sleep(for: .milliseconds(60))
        mouse(.leftMouseUp, at: point, in: panel)
        try await Task.sleep(for: .milliseconds(60))
    }

    @Test func standsOpenUnderTheNotchAndEndsInIt() async throws {
        let shell = shell()
        defer { end(shell) }
        let panel = try panel(shell), id = await desk.ask()
        #expect(await desk.isFront(id))
        #expect(await eventually { SurfaceFrame(of: panel).map { $0.width > 410 && $0.height > 150 && abs($0.top - screen.frame.maxY) < 1 } == true })
        desk.pass()
        desk.press(.leave, id)
        #expect(await eventually { SurfaceFrame(of: panel).map { $0.width < 190 && $0.height < 34 } == true && panel.frame == Self.notch.integral })
    }

    @Test(.onlyByEye) func growsOutOfTheNotchAndClosesBackIntoIt() async throws {
        let shell = shell()
        defer { end(shell) }
        let panel = try panel(shell)
        try await Task.sleep(for: .milliseconds(200))
        var last: SurfaceFrame?
        let (opening, closing) = try await SurfaceFrame.film(panel, opens: {
            let id = await desk.ask()
            #expect(await desk.isFront(id))
        }, closes: {
            last = SurfaceFrame(of: panel)
            desk.pass()
            desk.press(.leave, try #require(desk.store.front?.id))
        })
        let open = try #require(last)

        for frame in opening + closing {
            #expect(abs(frame.top - screen.frame.maxY) < 1, "\(screen.frame.maxY - frame.top) below the top at width \(frame.width)")
            #expect(abs(frame.centre - screen.frame.midX) < 2, "off by \(frame.centre - screen.frame.midX) at width \(frame.width)")
            #expect(frame.height < open.height * 1.12)
        }
        for (name, frames) in [("opening", opening), ("closing", closing)] {
            #expect(frames.contains { $0.isBetween }, "\(name): no frame between closed and open")
            #expect(frames.contains { $0.height > 60 && $0.height < open.height - 20 }, "\(name): no height between closed and open")
        }
        // Closing never grows again on its way, as it would if the card were emptied under it.
        for (before, after) in zip(closing, closing.dropFirst()) { #expect(after.height <= before.height + 1) }
        #expect(open.width > 410 && open.height > 150)
        #expect(closing.last!.width < 190 && closing.last!.height < 34)
        #expect(await eventually { panel.frame == Self.notch.integral })
    }

    @Test func aRealClickAnswersOnce() async throws {
        let shell = shell(), reply = FakeReply()
        defer { end(shell) }
        let id = await desk.ask(reply: reply)
        #expect(await desk.isFront(id))
        try await settle()
        let panel = try panel(shell)
        #expect(await eventually { desk.store.isRead }) // a short one is all there
        try await click("Allow", in: panel)
        #expect(reply.sent.isEmpty, "the store's clock has not moved: the button is dead")
        desk.pass()
        try await click("Allow", in: panel)
        #expect(await desk.isFront(nil))
        #expect(reply.sent == [.allow])
        #expect(!panel.isKeyWindow, "the keyboard stays with the app in use")
    }

    @Test func everyPartStandsUnderItsOwnName() async throws {
        let shell = shell()
        defer { end(shell) }
        #expect(await desk.isFront(await desk.ask("/tmp/a.md", as: "file_path", tool: "Write", more: [.init(label: "content", text: "Hello")])))
        try await settle()
        let panel = try panel(shell), parts = ["file_path", "/tmp/a.md", "content", "Hello"]
        var words = ""
        let isAllThere = await eventually {
            words = AccessibleTree(panel).words.joined(separator: "|")
            return parts.allSatisfy(words.contains)
        }
        #expect(isAllThere, "one of \(parts) is not in \(words)")
        #expect(!words.contains("command"))
    }

    /// Numbers, arrows and dots stand beside the command and are no part of it.
    @Test func voiceOverReadsTheCommandAlone() async throws {
        let shell = shell(), command = "echo " + String(repeating: "word ", count: 30) + "\ncat \u{5D0} > b "
        defer { end(shell) }
        #expect(await desk.isFront(await desk.ask(command)))
        try await settle()
        let panel = try panel(shell)
        #expect(await eventually { AccessibleTree(panel).words.contains { $0.hasSuffix(command) && $0.count <= command.count + 12 } }, "\(AccessibleTree(panel).words)")
    }

    @Test func aButtonPressedTooEarlyAndHeldDoesNothing() async throws {
        let shell = shell(), reply = FakeReply()
        defer { end(shell) }
        #expect(await desk.isFront(await desk.ask(reply: reply)))
        try await settle()
        let panel = try panel(shell), point = try middle(of: "Deny", in: panel)
        mouse(.leftMouseDown, at: point, in: panel)
        try await Task.sleep(for: .milliseconds(60))
        desk.pass(.seconds(3))
        mouse(.leftMouseUp, at: point, in: panel)
        try await Task.sleep(for: .milliseconds(100))
        #expect(reply.sent.isEmpty && desk.store.front != nil)
        try await click("Deny", in: panel)
        #expect(await eventually { reply.sent == [.deny] })
    }

    @Test func aClickThatBeganOnOneCardDoesNotEndOnTheNext() async throws {
        let shell = shell(), first = FakeReply(), second = FakeReply()
        defer { end(shell) }
        let a = await desk.ask(reply: first), b = await desk.ask(reply: second)
        #expect(await desk.isFront(a))
        try await settle()
        desk.pass()
        let panel = try panel(shell), point = try middle(of: "Allow", in: panel)
        mouse(.leftMouseDown, at: point, in: panel)
        try await Task.sleep(for: .milliseconds(60))
        await desk.broker.leaveToAgent(a)
        #expect(await desk.isFront(b))
        try await settle()
        #expect(await eventually { desk.store.isRead })
        desk.pass(.seconds(2))
        mouse(.leftMouseUp, at: point, in: panel)
        try await Task.sleep(for: .milliseconds(100))
        #expect(first.sent.isEmpty && second.sent.isEmpty && desk.store.front?.id == b)
        try await click("Allow", in: panel) // and the new one can be answered in its turn
        #expect(await eventually { second.sent == [.allow] })
    }

    @Test func aLongRequestHasToBeReadToItsEnd() async throws {
        // Animated scrolling needs a real display to go by.
        let shell = shell(reduceMotion: true), reply = FakeReply()
        defer { end(shell) }
        #expect(await desk.isFront(await desk.ask(long, reply: reply)))
        try await settle()
        desk.pass()
        let panel = try panel(shell)
        let open = try #require(SurfaceFrame(of: panel))
        #expect(open.height < SurfaceLayout.tallest)
        #expect(!desk.store.isRead)
        #expect(isOn("Allow", in: panel) == false)
        try await click("Allow", in: panel)
        #expect(reply.sent.isEmpty && desk.store.front != nil)
        var steps = 0
        while !desk.store.isRead, steps < 30 {
            #expect(await eventually { desk.store.isRead || button("More Below", in: panel) != nil }, "nothing says that there is more")
            if desk.store.isRead { break }
            try await click("More Below", in: panel)
            try await Task.sleep(for: .milliseconds(450))
            steps += 1
        }
        #expect(desk.store.isRead && steps > 2, "\(steps) steps")
        #expect(await eventually { button("More Below", in: panel) == nil && isOn("Allow", in: panel) == true })
        desk.pass()
        try await click("Allow", in: panel)
        #expect(await eventually { reply.sent == [.allow] })
    }

    /// One line that is not on the screen may be the one that matters.
    @Test func almostTheEndIsNotTheEnd() async throws {
        let shell = shell(), reply = FakeReply()
        defer { end(shell) }
        #expect(await desk.isFront(await desk.ask(long, reply: reply)))
        try await settle()
        desk.pass()
        let panel = try panel(shell)
        for rest in [59, 24, 13] as [CGFloat] { // the last line stands 12 above the edge
            panel.scrollToEnd(leaving: rest)
            try await Task.sleep(for: .milliseconds(150))
            #expect(!desk.store.isRead && isOn("Allow", in: panel) == false, "\(rest) points are left")
        }
        try await click("Allow", in: panel)
        #expect(reply.sent.isEmpty)
        panel.scrollToEnd()
        #expect(await eventually { desk.store.isRead })
    }

    /// The session becomes known, its name takes a line, and the buttons move down under the pointer.
    @Test func aCardThatGrowsHasDeadButtons() async throws {
        let shell = shell(), reply = FakeReply()
        defer { end(shell) }
        #expect(await desk.isFront(await desk.ask(reply: reply)))
        try await settle()
        desk.pass()
        let panel = try panel(shell), before = try middle(of: "Deny", in: panel)
        await desk.know()
        #expect(try await eventually { try middle(of: "Deny", in: panel).y < before.y - 10 })
        try await settle()
        try await click("Deny", in: panel)
        #expect(reply.sent.isEmpty && desk.store.front != nil)
        desk.pass()
        try await click("Deny", in: panel)
        #expect(await eventually { reply.sent == [.deny] })
    }

    /// The same command does something else in another folder of the same name.
    @Test func tellsInWhichFolderItRuns() async throws {
        let shell = shell()
        defer { end(shell) }
        #expect(await desk.isFront(await desk.ask("rm -rf build", folder: "~/work/production/shop")))
        try await settle()
        let panel = try panel(shell)
        #expect(await eventually { AccessibleTree(panel).words.contains { $0.contains("~/work/production/shop") } })
        await desk.ask("rm -rf build", folder: "/" + String(repeating: "far/", count: 60) + "shop")
        desk.pass()
        desk.press(.leave, try #require(desk.store.front?.id))
        try await settle()
        #expect(await eventually { AccessibleTree(panel).words.joined(separator: "|").contains(String(repeating: "far/", count: 60) + "shop") })
    }

    @Test func theLongestRequestOpensWithoutADelay() async throws {
        let shell = shell()
        defer { end(shell) }
        // As many different signs as fit into a request are the most work of all.
        let signs = String(String.UnicodeScalarView((0x4E00..<0x4E00 + 20_900).compactMap(Unicode.Scalar.init)))
        for text in [String(repeating: "a b", count: 65_000 / 3), String(repeating: "\n", count: 65_000), signs] {
            let start = ContinuousClock.now
            let id = await desk.ask(text)
            #expect(await desk.isFront(id))
            let panel = try panel(shell)
            panel.contentView?.layoutSubtreeIfNeeded()
            panel.displayIfNeeded()
            let took = start.duration(to: .now)
            print("LONGEST \(text.count) characters: \(took)")
            #expect(took < .milliseconds(1000))
            try await settle()
            #expect(!desk.store.isRead && desk.store.front?.id == id)
            desk.pass()
            desk.press(.leave, id)
            try await settle()
        }
    }

    /// "Read to the end" is only true when the end is on the screen: here a command hides behind as many lines as fit into a request.
    @Test(arguments: ["\n", "a\n", "word "])
    func theEndIsReallyDrawn(filler: String) async throws {
        let shell = shell()
        defer { end(shell) }
        #expect(await desk.isFront(await desk.ask(String(repeating: filler, count: 65_000 / filler.count) + "\n" + String(repeating: "#", count: 40))))
        try await settle()
        let panel = try panel(shell)
        #expect(!desk.store.isRead)
        panel.scrollToEnd()
        #expect(await eventually { desk.store.isRead })
        // Drawn a moment after it has come into view: later on a busy Mac.
        var ink = 0
        #expect(try await eventually {
            ink = try inkOfTheLastLine(in: panel)
            return ink > 1000
        }, "\(ink) bright points where forty characters should be")
    }

    private func inkOfTheLastLine(in panel: NSPanel) throws -> Int {
        let view = try #require(panel.contentView), bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let scale = CGFloat(bitmap.pixelsWide) / view.bounds.width
        let buttons = try middle(of: "Leave to Claude", in: panel)
        // The last line stands about 45 points above the buttons, at the left of the text.
        let bottom = Int((panel.frame.maxY - buttons.y - 30) * scale), left = Int((SurfaceLayout.shadowMargin.width + 42) * scale)
        return (bottom - Int(34 * scale)..<bottom).reduce(0) { sum, y in
            sum + (left..<left + Int(250 * scale)).count { (bitmap.colorAt(x: $0, y: y)?.usingColorSpace(.deviceRGB)?.greenComponent ?? 0) > 0.7 }
        }
    }

    @Test func movesToAnotherDisplayWithDeadButtons() async throws {
        let other = Screen(id: 10, frame: CGRect(x: -17000, y: -20000, width: 2560, height: 1440))
        world.screens.insert(other, at: 1)
        let shell = shell(), reply = FakeReply()
        defer { end(shell) }
        #expect(await desk.isFront(await desk.ask(reply: reply)))
        try await settle()
        desk.pass()
        world.screens = [other]
        shell.arrange()
        try await settle()
        let panel = try panel(shell, 10)
        #expect(await eventually { shell.surfaces.count == 1 && button("Deny", in: panel) != nil })
        try await click("Deny", in: panel)
        #expect(reply.sent.isEmpty)
        // Another resolution of the same display moves the card as well.
        desk.pass()
        world.screens = [Screen(id: 10, frame: CGRect(x: -17000, y: -20000, width: 1920, height: 1080))]
        shell.arrange()
        try await Task.sleep(for: .milliseconds(200))
        try await click("Deny", in: panel)
        #expect(reply.sent.isEmpty)
        desk.pass()
        try await click("Deny", in: panel)
        #expect(await eventually { reply.sent == [.deny] })
    }

    @Test func aNoticeOpensTheSessionAndHasNothingToAllow() async throws {
        await desk.know()
        var opened: [String] = []
        let shell = shell { opened.append($0.name); return true }
        defer { end(shell) }
        #expect(await desk.isFront(await desk.ask(tool: "ExitPlanMode", obstacle: .needsMoreThanYesOrNo)))
        try await settle()
        desk.pass()
        let panel = try panel(shell)
        #expect(await eventually { button("Dismiss", in: panel) != nil })
        #expect(button("Allow", in: panel) == nil && button("Deny", in: panel) == nil)
        try await click("Open Session", in: panel)
        #expect(await desk.isFront(nil))
        #expect(opened == ["Checkout tests"])
    }

    @Test func aNoticeOfAnUnknownSessionCanOnlyBeDismissed() async throws {
        let shell = shell()
        defer { end(shell) }
        #expect(await desk.isFront(await desk.ask(session: nil, obstacle: .unreadable)))
        try await settle()
        desk.pass()
        let panel = try panel(shell)
        #expect(await eventually { button("Dismiss", in: panel) != nil })
        #expect(button("Open Session", in: panel) == nil)
        try await click("Dismiss", in: panel)
        #expect(await desk.isFront(nil))
    }

    @Test func theListComesBackWhenItWasOpen() async throws {
        await desk.know(.working)
        let shell = shell()
        defer { end(shell) }
        shell.surfaces[9]?.handle(.clicked)
        try await settle()
        let id = await desk.ask()
        #expect(await desk.isFront(id))
        let panel = try panel(shell)
        let swap = try await SurfaceFrame.record(panel)
        try await settle()
        #expect(await eventually { button("Allow", in: panel) != nil })
        desk.pass()
        desk.press(.leave, id)
        let back = try await SurfaceFrame.record(panel)
        for frame in swap + back { #expect(abs(frame.top - screen.frame.maxY) < 1 && frame.width > 410) } // it never closes in between
        #expect(await eventually { shell.surfaces[9]?.model.mode == .pinned && button("Allow", in: panel) == nil })
    }

    /// The time left is drawn once a second, not with every frame.
    @Test func atRestTheCardDrawsNextToNothing() async throws {
        let shell = shell()
        defer { end(shell) }
        #expect(await desk.isFront(await desk.ask()))
        try await settle()
        // Of this thread, which draws.
        func processorTime() -> Double {
            var time = timespec()
            clock_gettime(CLOCK_THREAD_CPUTIME_ID, &time)
            return Double(time.tv_sec) + Double(time.tv_nsec) / 1e9
        }
        let before = processorTime()
        try await Task.sleep(for: .seconds(3))
        let used = processorTime() - before
        print("AT REST \(used) s of processor time in 3 s")
        #expect(used < 0.3)
        withExtendedLifetime(shell) {}
    }
}
