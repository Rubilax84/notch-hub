import AppKit
import Foundation
@testable import NotchHub
@testable import NotchShell
import Testing
import TestSupport
import Transport

@MainActor
struct StartTests {
    @Test func goesOnWithoutAnsweringUnlessAnotherCopyRuns() {
        #expect(AnsweringStart {} == .on)
        #expect(AnsweringStart { throw SocketFolder.Failure.inUse } == .notNeeded)
        #expect(AnsweringStart { throw SocketFolder.Failure.openToOthers } == .off)
        #expect(AnsweringStart { throw CocoaError(.fileNoSuchFile) } == .off)
    }

    @Test func aSecondCopyHasTheFirstShowItselfAndQuitsUnseen() async throws {
        let scratch = try ScratchFolder(), first = RequestEngine()
        try first.start(in: SocketFolder(scratch.url))
        defer { first.stop() }
        var steps: [String] = []
        let settings = try ScratchSettings()
        let second = AppDelegate(socketFolder: SocketFolder(scratch.url), preferences: Preferences(settings.defaults), openOther: { steps.append("open the first") }) { steps.append("quit") }
        _ = NSApplication.shared
        second.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        #expect(await eventually { steps == ["open the first", "quit"] }) // in this order: afterwards nobody would ask for it
        #expect(!NSApplication.shared.windows.contains { $0 is NotchPanel })
    }
}
