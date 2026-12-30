import Core
import Foundation
@testable import SessionOpening
import Testing

struct SessionHostTests {
    /// 40 was started by 30, that by 20, that by 10, which is the app.
    private let host = SessionHost { process in [40, 30, 20, 10].drop { $0 != process }.map { $0 } }

    private func session(_ name: String, _ process: Int32, link: Bool = false, on computer: String? = nil) -> Session {
        Session(id: SessionID(source: AgentSource(name: "Agent", computer: computer), value: name), name: name, folder: URL(filePath: "/tmp"), activity: .idle, since: .now, processID: process, link: link ? URL(string: "claude://\(name)") : nil)
    }

    private func name(_ session: Session, among others: Session...) -> String { host.host(of: session, among: others + [session]).name }

    @Test func oneThatAnotherHasStartedIsSeenThere() {
        #expect(name(session("helper", 40), among: session("chat", 20, link: true)) == "chat")
        #expect(name(session("helper", 40), among: session("between", 30), session("chat", 20)) == "chat", "the one the user has begun")
    }

    @Test func oneThatNobodyHasStartedIsItsOwn() {
        #expect(name(session("own", 30)) == "own")
        #expect(name(session("own", 30), among: session("helper", 40), session("elsewhere", 7)) == "own", "what it has started itself is not its window")
        #expect(name(session("own", 30), among: session("beside", 30, link: true)) == "own", "the same process has started neither")
    }

    @Test func aLinkLeadsToTheVerySession() {
        #expect(name(session("own", 40, link: true), among: session("chat", 20, link: true)) == "own")
        #expect(name(session("helper", 40), among: session("first", 20), session("linked", 20, link: true)) == "linked", "of several in one process")
    }

    /// The numbers of processes on a server have nothing to do with those here.
    @Test func serversAreLeftOut() {
        #expect(name(session("helper", 40), among: session("server", 20, on: "dev-vm")) == "helper")
        #expect(name(session("server", 40, on: "dev-vm"), among: session("chat", 20)) == "server")
    }
}
