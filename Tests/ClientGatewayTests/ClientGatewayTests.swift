import Activities
@testable import ClientGateway
import Foundation
@testable import notch_hub
import Synchronization
import Testing
import TestSupport
@testable import Transport

struct ClientWireTests {
    private func read(_ text: String) -> (message: ClientMessage, from: String?)? { ClientWire.read(Data(text.utf8)) }

    @Test func readsWhatIsDocumented() throws {
        let all = try #require(read(#"{"version":1,"from":"me","show":{"id":"a","title":"T","detail":"D","state":"waiting","progress":0.5,"values":[["Left","1 min"],["odd"]],"buttons":[["stop","Stop"]],"symbol":"hammer","ttl":5}}"#))
        let activity = Activity(id: "a", title: "T", detail: "D", state: .waiting, progress: 0.5, values: [("Left", "1 min")], buttons: [("stop", "Stop")], symbol: "hammer")!
        #expect(all.message == .show(activity, lifetime: .seconds(5)) && all.from == "me")
        #expect(read(#"{"version":1,"show":{"id":"a","title":"T"}}"#)?.message == .show(Activity(id: "a", title: "T")!, lifetime: .seconds(60)))
        #expect(read(#"{"version":1,"end":"a"}"#)?.message == .end(id: "a") && read(#"{"version":1,"wait":"a"}"#)?.message == .awaitPress(id: "a"))
        #expect(read(#"{"version":1,"show":{"id":"a","title":"T","ttl":-5,"later":true}}"#)?.message == .show(Activity(id: "a", title: "T")!, lifetime: .zero))
    }

    @Test(arguments: [
        "", "[]", #"{"version":2,"end":"a"}"#, #"{"end":"a"}"#, #"{"version":1}"#, #"{"version":1,"end":"a","wait":"a"}"#, #"{"version":1,"show":{"id":"a","title":"T"},"end":"a"}"#,
        #"{"version":1,"show":{"id":"a"}}"#, #"{"version":1,"show":{"id":"a","title":" "}}"#, #"{"version":1,"show":{"id":"a","title":"T","state":"great"}}"#,
    ])
    func refusesTheRest(text: String) { #expect(read(text) == nil) }

    @Test func aHugeMessageIsNotLookedInto() {
        let body = { #"{"version":1,"end":"a","x":"\#(String(repeating: "x", count: $0))"}"# }
        #expect(read(body(1000)) != nil && read(body(ClientWire.limit)) == nil)
    }

    @Test func writes() {
        let words = { String(decoding: ClientWire.write($0), as: UTF8.self) }
        #expect([.shown, .ended, .asked, .pressed("a"), .refused(.tooMany)].map(words) == [
            #"{"status":"shown","version":1}"#, #"{"status":"ended","version":1}"#, #"{"status":"asked","version":1}"#,
            #"{"button":"a","status":"pressed","version":1}"#, #"{"status":"refused","version":1,"why":"tooMany"}"#,
        ])
    }

    @Test func aSignatureCountsMoreThanAName() async {
        let payload = Data(#"{"version":1,"from":"Claude","end":"a"}"#.utf8)
        func client(_ signer: CodeSigner?, _ payload: Data) async -> (Client?, ClientReply) {
            let seen = Mutex<Client?>(nil)
            let reply = await SocketDoor.reply(to: payload, from: signer) { client, _ in seen.withLock { $0 = client }; return .ended }
            return (seen.withLock { $0 }, reply)
        }
        #expect(await client(CodeSigner(team: "T", identifier: "org.x", name: "X"), payload).0 == .signed(team: "T", identifier: "org.x", name: "X"))
        #expect(await client(nil, payload).0 == .named("Claude"))
        #expect(await client(nil, Data(#"{"version":1,"end":"a"}"#.utf8)).1 == .refused(.notUnderstood))
        #expect(await client(nil, Data("?".utf8)).1 == .refused(.notUnderstood))
    }
}

struct CommandTests {
    private func object(_ words: String...) throws -> NSDictionary { try #require(try JSONSerialization.jsonObject(with: Command(words).message) as? NSDictionary) }

    @Test func writesTheMessage() throws {
        #expect(try object("show", "--from", "s", "--id", "a", "--title", "T", "--progress", "0.4", "--value", "Left=1=2", "--button", "x=X", "--ttl", "9") ==
            ["version": 1, "from": "s", "show": ["id": "a", "title": "T", "progress": 0.4, "values": [["Left", "1=2"]], "buttons": [["x", "X"]], "ttl": 9]])
        #expect(try object("end", "--from", "s", "--id", "a") == ["version": 1, "from": "s", "end": "a"])
        #expect(try object("wait", "--from", "s", "--id", "a") == ["version": 1, "from": "s", "wait": "a"])
        #expect(try Command(["wait", "--from", "s", "--id", "a"]).patience == .seconds(3600) && Command(["wait", "--from", "s", "--id", "a", "--timeout", "3"]).patience == .seconds(3))
    }

    /// Whatever the command writes, the hub reads.
    @Test func theHubUnderstandsIt() throws {
        let sent = try Command(["show", "--from", "s", "--id", "a", "--title", "T", "--detail", "D", "--state", "failed", "--symbol", "hammer", "--value", "a=b"])
        let got = try #require(ClientWire.read(sent.message))
        #expect(got.message == .show(Activity(id: "a", title: "T", detail: "D", state: .failed, values: [("a", "b")], symbol: "hammer")!, lifetime: .seconds(60)) && got.from == "s")
    }

    @Test(arguments: [
        ([], "show, wait or end?"), (["go"], "show, wait or end?"), (["end", "--from", "s"], "--id is missing"), (["end", "--id", "s"], "--from is missing"),
        (["show", "--from", "s", "--id", "a"], "--title is missing"), (["end", "--title", "s"], "--title is not known"), (["end", "from", "s"], "from is not known"),
        (["end", "--id"], "--id needs a value"), (["show", "--value", "a"], "--value is written name=text"), (["show", "--from", "s", "--id", "a", "--title", "T", "--ttl", "x"], "--ttl is a number"),
    ])
    func saysWhatIsWrong(words: [String], text: String) { #expect(throws: Command.Wrong(text: text)) { try Command(words) } }

    @Test func aScriptGoesOnWithoutTheHub() throws {
        let show = try Command(["end", "--from", "s", "--id", "a"]), wait = try Command(["wait", "--from", "s", "--id", "a"])
        func outcome(_ command: Command, _ reply: String?) -> Outcome { Outcome(of: command, reply: reply.map { Data($0.utf8) }) }
        #expect(outcome(show, nil).printed == "no hub" && outcome(show, nil).status == 0)
        #expect(outcome(show, #"{"status":"refused","why":"tooMany"}"#).printed == "refused: tooMany" && outcome(show, #"{"status":"shown"}"#).printed == "shown")
        #expect(outcome(wait, nil).printed == nil && outcome(wait, nil).status == 1 && outcome(wait, #"{"status":"ended"}"#).status == 1)
        #expect(outcome(wait, #"{"status":"pressed","button":"stop"}"#).printed == "stop" && outcome(wait, #"{"status":"pressed","button":"stop"}"#).status == 0)
    }
}

/// The command and the door, over a real socket.
struct WholeWayTests {
    private let scratch: ScratchFolder
    private let folder: SocketFolder

    init() throws {
        scratch = try ScratchFolder()
        folder = SocketFolder(scratch.url, socket: "hub.sock")
    }

    private func ask(_ words: String...) async throws -> Outcome {
        let command = try Command(words), requirement = CodeRequirement(try ownRequirement()), folder = folder
        return await withCheckedContinuation { continuation in Thread.detachNewThread { continuation.resume(returning: .ask(command, in: folder, trusting: requirement)) } }
    }

    @Test func oneThatWaitsKeepsNobodyWaitingAndIsLetGoWhenItHangsUp() async throws {
        let pressed = AsyncStream<Void>.makeStream(), ended = Mutex(false), names = Mutex<Set<String>>([])
        let serving = Task { [folder] in
            await SocketDoor(in: folder).serve { client, message in
                names.withLock { _ = $0.insert(client.name) }
                guard case .awaitPress(let id) = message else { return .shown }
                if id == "leaves" {
                    try? await Task.sleep(for: .seconds(60))
                    ended.withLock { $0 = Task.isCancelled }
                    return .ended
                }
                for await _ in pressed.stream { return .pressed("stop") }
                return .ended
            }
        }
        #expect(await eventually { FileManager.default.fileExists(atPath: folder.socketPath) })
        async let waiting = ask("wait", "--from", "s", "--id", "a", "--timeout", "10")
        try await Task.sleep(for: .milliseconds(50))
        #expect(try await ask("show", "--from", "s", "--id", "a", "--title", "T").printed == "shown")
        pressed.continuation.yield()
        #expect(try await waiting.printed == "stop")
        #expect(try await ask("wait", "--from", "s", "--id", "leaves", "--timeout", "0.1").status == 1)
        #expect(await eventually { ended.withLock { $0 } })
        #expect(names.withLock { $0 } == ["s"], "the tests are signed by nobody")
        serving.cancel()
        await serving.value
        #expect(try await ask("end", "--from", "s", "--id", "a").printed == "no hub")
    }

    @Test func aDoorThatIsTakenEndsAtOnce() async throws {
        let server = try SocketServer(in: folder)
        await SocketDoor(in: folder).serve { _, _ in .shown }
        server.stop()
    }
}
