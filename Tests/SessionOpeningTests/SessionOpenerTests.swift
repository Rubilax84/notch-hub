import AppKit
import Core
@testable import SessionOpening
import SystemWatch
import Testing

@MainActor
struct SessionOpenerTests {
    private func session(_ processID: Int32, on computer: String? = nil) -> Session {
        let id = SessionID(source: AgentSource(name: "Claude", computer: computer), value: "s")
        return Session(id: id, name: "", folder: URL(filePath: "/tmp"), activity: .idle, since: .now, processID: processID)
    }

    private struct InWarp: VariableFinding {
        func variable(_ name: String, of processID: Int32) -> String? { processID == 5 ? "warp://session/" + String(repeating: "a", count: 32) : nil }
    }

    @Test func theSessionsOwnLinkComesBeforeThatOfItsPane() throws {
        let own = try #require(URL(string: "claude://one")), warp = "dev.warp.Warp-Stable"
        let linked = Session(id: SessionID(source: AgentSource(name: "Claude"), value: "s"), name: "", folder: URL(filePath: "/tmp"), activity: .idle, since: .now, processID: 5, link: own)
        #expect(SessionOpener.link(to: linked, in: warp, InWarp()) == own)
        #expect(SessionOpener.link(to: session(5), in: warp, InWarp())?.scheme == "warp" && SessionOpener.link(to: session(6), in: warp, InWarp()) == nil)
        #expect(SessionOpener.link(to: session(5), in: "com.apple.Terminal", InWarp()) == nil)
    }

    @Test func findsNoAppAboveLaunchd() {
        #expect(SessionOpener().owner(of: session(1)) == nil)
        #expect(!SessionOpener().hasWindow(session(1)) && !SessionOpener().open(session(1)))
    }

    /// The number of a process on a server may be that of an app here, which has nothing to do with it.
    @Test func aSessionOnAnotherComputerIsNoAppHere() throws {
        let app = try #require(NSWorkspace.shared.runningApplications.first { $0.activationPolicy == .regular }).processIdentifier
        #expect(SessionOpener().owner(of: session(app))?.processIdentifier == app)
        #expect(SessionOpener().owner(of: session(app, on: "dev-vm")) == nil)
        #expect(!SessionOpener().open(session(1, on: "dev-vm")))
    }
}
