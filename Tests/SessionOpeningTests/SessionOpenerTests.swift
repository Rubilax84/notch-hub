import AppKit
import Core
@testable import SessionOpening
import Testing

@MainActor
struct SessionOpenerTests {
    private func session(_ processID: Int32, on computer: String? = nil) -> Session {
        let id = SessionID(source: AgentSource(name: "Claude", computer: computer), value: "s")
        return Session(id: id, name: "", folder: URL(filePath: "/tmp"), activity: .idle, since: .now, processID: processID)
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
