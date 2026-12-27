import AppKit
import Core
import Foundation
@testable import NotchHub
import Testing
import TestSupport
import Transport

/// The whole way: Claude's JSON into the built helper, through the socket to the broker, and the decision back out.
/// One after the other, since a sign such as sleep reaches every engine in the process.
@Suite(.serialized, .timeLimit(.minutes(1)))
@MainActor
struct RequestEngineTests {
    private let scratch: ScratchFolder
    private let engine = RequestEngine()

    init() throws { scratch = try ScratchFolder() }

    private func ask(tool: String = "Bash", session: String = "s", command: String = "touch a") throws -> HelperRun {
        let helper = try HelperRun(in: scratch, requirement: ownRequirement(), environment: ["CLAUDE_CODE_ENTRYPOINT": "cli"])
        helper.send(Data("""
            {"hook_event_name":"PermissionRequest","session_id":"\(session)","cwd":"/tmp","tool_name":"\(tool)","tool_input":{"command":"\(command)"}}
            """.utf8))
        return helper
    }

    private func cards(until condition: ([RequestCard]) -> Bool) async -> [RequestCard] {
        for await cards in await engine.broker.snapshots() where condition(cards) { return cards }
        return []
    }

    @Test(arguments: [
        (Decision.allow, #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}"#),
        (.deny, #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"deny","message":"The user denied this in Notch Hub."}}}"#),
    ])
    func carriesADecisionBack(decision: Decision, printed: String) async throws {
        try engine.start(in: SocketFolder(scratch.url))
        defer { engine.stop() }
        let helper = try ask()
        let card = try #require(await cards { !$0.isEmpty }.first)
        #expect(card.request.parts == [.init(label: "command", text: "touch a")])
        #expect(await engine.broker.decide(card.id, decision) == .sent)
        let result = await helper.result()
        #expect(String(decoding: result.printed, as: UTF8.self) == printed)
        #expect(result.complained.isEmpty && result.status == 0)
    }

    @Test func twoIdenticalRequestsAtOnceGetTheirOwnAnswers() async throws {
        try engine.start(in: SocketFolder(scratch.url))
        defer { engine.stop() }
        let first = try ask()
        let a = try #require(await cards { $0.count == 1 }.first)
        let second = try ask()
        let b = try #require(await cards { $0.count == 2 }.last)
        #expect(await engine.broker.decide(a.id, .deny) == .sent)
        #expect(await engine.broker.decide(b.id, .allow) == .sent)
        #expect(await first.result().printed.contains(Data("deny".utf8)))
        #expect(await second.result().printed.contains(Data("allow".utf8)))
    }

    @Test func aNoticeLetsTheHookGo() async throws {
        try engine.start(in: SocketFolder(scratch.url))
        defer { engine.stop() }
        let result = await (try ask(tool: "ExitPlanMode")).result()
        #expect(result.printed.isEmpty && result.status == 0)
        #expect(await cards { !$0.isEmpty }.map(\.kind) == [.notice(.needsMoreThanYesOrNo)])
    }

    @Test func aHookThatIsStoppedTakesItsCardAway() async throws {
        try engine.start(in: SocketFolder(scratch.url))
        defer { engine.stop() }
        let helper = try ask()
        let card = try #require(await cards { !$0.isEmpty }.first)
        helper.process.terminate()
        #expect(await cards { $0.isEmpty }.isEmpty)
        #expect(await engine.broker.decide(card.id, .allow) == .gone)
        #expect(await helper.result().printed.isEmpty)
    }

    @Test(arguments: [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification])
    func aMacNobodyLooksAtLetsTheHookGo(sign: Notification.Name) async throws {
        try engine.start(in: SocketFolder(scratch.url))
        defer { engine.stop() }
        let helper = try ask()
        _ = await cards { !$0.isEmpty }
        // Only this process hears it, unlike the real one.
        NSWorkspace.shared.notificationCenter.post(name: sign, object: nil)
        #expect(await cards { $0.isEmpty }.isEmpty)
        #expect(await helper.result().printed.isEmpty)
    }

    @Test func stoppingLetsTheHookGo() async throws {
        try engine.start(in: SocketFolder(scratch.url))
        let helper = try ask()
        _ = await cards { !$0.isEmpty }
        engine.stop()
        let result = await helper.result()
        #expect(result.printed.isEmpty && result.status == 0)
        #expect(await cards { $0.isEmpty }.isEmpty)
    }

    @Test func aSecondCopyDoesNotStart() throws {
        try engine.start(in: SocketFolder(scratch.url))
        defer { engine.stop() }
        #expect(throws: SocketFolder.Failure.inUse) { try RequestEngine().start(in: SocketFolder(scratch.url)) }
    }

    @Test func theBrokerSeesTheSessions() async throws {
        struct Fake: SessionSource {
            let lists: [[Session]]
            func snapshots() -> AsyncStream<[Session]> {
                AsyncStream { continuation in
                    lists.forEach { continuation.yield($0) }
                    continuation.finish()
                }
            }
        }
        try engine.start(in: SocketFolder(scratch.url))
        defer { engine.stop() }
        let helper = try ask(session: "gone")
        _ = await cards { !$0.isEmpty }
        let session = Session(id: "gone", name: "", folder: scratch.url, activity: .working, since: .now, processID: 1)
        for await _ in engine.watching(Fake(lists: [[session], []])).snapshots() {}
        #expect(await cards { $0.isEmpty }.isEmpty)
        #expect(await helper.result().printed.isEmpty)
    }
}
