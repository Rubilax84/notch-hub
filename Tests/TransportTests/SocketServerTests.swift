import Foundation
import Synchronization
import Testing
import TestSupport
@testable import Transport

/// A client written out by hand, so that it can misbehave.
private struct RawClient {
    let socket: Socket

    init(_ folder: SocketFolder) throws { socket = try Socket.connect(to: folder.socketPath) }

    /// What comes until the server hangs up, or until `count` bytes are there.
    func read(_ count: Int = .max) async -> Data {
        var all = Data()
        for _ in 0..<3000 where all.count < count {
            switch socket.read() {
            case .bytes(let piece): all.append(piece)
            case .nothingYet: try? await Task.sleep(for: .milliseconds(1))
            case .ended: return all
            }
        }
        return all
    }

    func hasBeenHungUpOn() async -> Bool {
        await eventually { socket.read() == .ended }
    }
}

/// A time without descriptors, begun and ended by a test.
private final class Shortage: Sendable {
    private let state = Mutex((isOn: false, failures: 0))
    var failures: Int { state.withLock { $0.failures } }
    func begin() { state.withLock { $0.isOn = true } }
    func end() { state.withLock { $0.isOn = false } }
    func accept(_ listener: Socket) -> Socket.Accepted {
        let fails = state.withLock { state in
            if state.isOn { state.failures += 1 }
            return state.isOn
        }
        return fails ? .failed : listener.accept()
    }
}

/// Holds the queue of a server from the next client on, until a test lets go of it.
private final class HeldQueue: Sendable {
    private let release = DispatchSemaphore(value: 0)
    private let state = Mutex((isArmed: false, isHeld: false))
    var isHeld: Bool { state.withLock { $0.isHeld } }
    func arm() { state.withLock { $0.isArmed = true } }
    func letGo() { release.signal() }
    func accept(_ listener: Socket) -> Socket.Accepted {
        let holds = state.withLock { state in
            if state.isArmed { state = (false, true); return true }
            return false
        }
        if holds { release.wait() }
        return listener.accept()
    }
}

@Suite(.timeLimit(.minutes(1)))
struct SocketServerTests {
    private let scratch: ScratchFolder
    private let folder: SocketFolder
    private let acknowledgement = Data([1, 2, 0, 0, 0, 0])

    init() throws {
        scratch = try ScratchFolder()
        folder = SocketFolder(scratch.url)
    }

    private func request(_ text: String = "ask") throws -> Data { try Frame(.request, Data(text.utf8)).bytes }

    @Test func takesAcknowledgesAndAnswersARequest() async throws {
        let server = try SocketServer(in: folder)
        defer { server.stop() }
        var events = server.events.makeAsyncIterator()
        let client = try RawClient(folder)
        defer { client.socket.close() }
        let bytes = try request()
        #expect(client.socket.write(bytes.prefix(4)) == 4)
        try await Task.sleep(for: .milliseconds(10))
        #expect(client.socket.read() == .nothingYet) // no word before the request is whole
        #expect(client.socket.write(Data(bytes.dropFirst(4))) == bytes.count - 4)
        guard case .received(let connection, let payload) = await events.next() else { Issue.record("no request"); return }
        #expect(payload == Data("ask".utf8))
        #expect(await client.read(6) == acknowledgement)
        #expect(await connection.reply(Data("yes".utf8)) == .complete)
        #expect(await connection.reply(Data("no".utf8)) == .nothing)
        connection.close()
        #expect(try await client.read() == Frame(.reply, Data("yes".utf8)).bytes)
        guard case .closed(connection.id) = await events.next() else { Issue.record("no end"); return }
    }

    @Test func twoClientsHaveTheirOwnConnections() async throws {
        let server = try SocketServer(in: folder)
        defer { server.stop() }
        var events = server.events.makeAsyncIterator()
        var clients: [RawClient] = [], connections: [any Connection] = []
        defer { clients.forEach { $0.socket.close() } }
        for _ in 0..<2 {
            let client = try RawClient(folder)
            _ = client.socket.write(try request())
            clients.append(client)
            if case .received(let connection, _) = await events.next() { connections.append(connection) }
        }
        try #require(connections.count == 2 && connections[0].id != connections[1].id)
        #expect(await connections[1].reply(Data("b".utf8)) == .complete)
        #expect(await connections[0].reply(Data("a".utf8)) == .complete)
        #expect(await clients[0].read().last == UInt8(ascii: "a"))
        #expect(await clients[1].read().last == UInt8(ascii: "b"))
    }

    @Test func tellsWhenAWaitingClientLeaves() async throws {
        let server = try SocketServer(in: folder)
        defer { server.stop() }
        var events = server.events.makeAsyncIterator()
        let client = try RawClient(folder)
        _ = client.socket.write(try request())
        guard case .received(let connection, _) = await events.next() else { Issue.record("no request"); return }
        client.socket.close()
        guard case .closed(connection.id) = await events.next() else { Issue.record("no end"); return }
        #expect(await connection.reply(Data("yes".utf8)) == .nothing)
    }

    /// The answer and the leaving meet: whatever is told, it is not "complete" to nobody who was already gone.
    @Test func anAnswerToOneJustGoneIsNotComplete() async throws {
        let server = try SocketServer(in: folder)
        defer { server.stop() }
        var events = server.events.makeAsyncIterator()
        for _ in 0..<50 {
            let client = try RawClient(folder)
            _ = client.socket.write(try request())
            guard case .received(let connection, _) = await events.next() else { Issue.record("no request"); return }
            client.socket.close()
            #expect(await connection.reply(Data("yes".utf8)) == .nothing)
            guard case .closed = await events.next() else { Issue.record("no end"); return }
        }
    }

    @Test func hangingUpWithoutAnAnswerSaysNothing() async throws {
        let server = try SocketServer(in: folder)
        defer { server.stop() }
        var events = server.events.makeAsyncIterator()
        let client = try RawClient(folder)
        defer { client.socket.close() }
        _ = client.socket.write(try request())
        guard case .received(let connection, _) = await events.next() else { Issue.record("no request"); return }
        connection.close()
        #expect(await client.read() == acknowledgement)
        #expect(await connection.reply(Data("yes".utf8)) == .nothing)
    }

    @Test(arguments: [Data(), Data(count: Frame.payloadLimit + 1)])
    func anAnswerThatFitsNoFrameIsNotSent(payload: Data) async throws {
        let server = try SocketServer(in: folder)
        defer { server.stop() }
        var events = server.events.makeAsyncIterator()
        let client = try RawClient(folder)
        defer { client.socket.close() }
        _ = client.socket.write(try request())
        guard case .received(let connection, _) = await events.next() else { Issue.record("no request"); return }
        #expect(await connection.reply(payload) == .nothing)
        #expect(await client.read() == acknowledgement)
    }

    @Test func anAnswerThatFindsNoRoomIsPartial() async throws {
        let server = try SocketServer(in: folder)
        defer { server.stop() }
        var events = server.events.makeAsyncIterator()
        let client = try RawClient(folder)
        defer { client.socket.close() }
        _ = client.socket.write(try request())
        guard case .received(let connection, _) = await events.next() else { Issue.record("no request"); return }
        #expect(await connection.reply(Data(count: Frame.payloadLimit)) == .partial)
    }

    @Test(arguments: [
        Data([9, 1, 0, 0, 0, 1, 7]),        // another version
        Data([1, 1, 0, 0, 0, 0]),           // empty
        Data([1, 1, 0, 16, 0, 1]),          // too large
        Data([1, 3, 0, 0, 0, 1, 7]),        // a reply where a request belongs
        Data([1, 1, 0, 0, 0, 1, 7, 8]),     // more than one request
    ])
    func hangsUpOnABadRequestWithoutTellingAnybody(bytes: Data) async throws {
        let server = try SocketServer(in: folder)
        let client = try RawClient(folder)
        defer { client.socket.close() }
        _ = client.socket.write(bytes)
        #expect(await client.read().isEmpty)
        server.stop()
        for await event in server.events { Issue.record("told of \(event)") }
    }

    @Test func aWaitingClientThatTalksIsHungUpOn() async throws {
        let server = try SocketServer(in: folder)
        defer { server.stop() }
        var events = server.events.makeAsyncIterator()
        let client = try RawClient(folder)
        defer { client.socket.close() }
        _ = client.socket.write(try request())
        guard case .received = await events.next() else { Issue.record("no request"); return }
        _ = client.socket.write(Data([1]))
        guard case .closed = await events.next() else { Issue.record("no end"); return }
        #expect(await client.read() == acknowledgement)
    }

    @Test func aClientThatDoesNotAskInTimeIsLetGoButOneThatWaitsIsNot() async throws {
        let server = try SocketServer(in: folder, limits: .init(request: .milliseconds(50)))
        defer { server.stop() }
        var events = server.events.makeAsyncIterator()
        let silent = try RawClient(folder), half = try RawClient(folder), waiting = try RawClient(folder)
        defer { [silent, half, waiting].forEach { $0.socket.close() } }
        _ = half.socket.write(try request().prefix(8))
        _ = waiting.socket.write(try request())
        #expect(await silent.hasBeenHungUpOn())
        #expect(await half.hasBeenHungUpOn())
        try await Task.sleep(for: .milliseconds(60))
        guard case .received(let connection, _) = await events.next() else { Issue.record("no request"); return }
        #expect(await connection.reply(Data("yes".utf8)) == .complete)
    }

    @Test func oneTooManyIsTurnedAwayAndAFreePlaceIsGivenAgain() async throws {
        let server = try SocketServer(in: folder, limits: .init(connections: 2))
        defer { server.stop() }
        var events = server.events.makeAsyncIterator()
        let first = try RawClient(folder), second = try RawClient(folder)
        for client in [first, second] {
            _ = client.socket.write(try request())
            _ = await events.next()
        }
        let third = try RawClient(folder)
        _ = third.socket.write(try request())
        #expect(await third.read().isEmpty) // not even an acknowledgement
        third.socket.close()
        first.socket.close()
        guard case .closed = await events.next() else { Issue.record("no end"); return }
        let fourth = try RawClient(folder)
        _ = fourth.socket.write(try request())
        #expect(await fourth.read(6) == acknowledgement)
        [second, fourth].forEach { $0.socket.close() }
    }

    @Test func aStrangerIsTurnedAway() async throws {
        let server = try SocketServer(in: folder, limits: .init(), isAllowed: { !Peer.isOwned(by: getuid(), $0) })
        let client = try RawClient(folder)
        defer { client.socket.close() }
        _ = client.socket.write(try request())
        #expect(await client.read().isEmpty)
        server.stop()
        for await event in server.events { Issue.record("told of \(event)") }
    }

    @Test func knowsWhoseProcessIsAtTheOtherEnd() throws {
        let server = try SocketServer(in: folder)
        defer { server.stop() }
        let client = try RawClient(folder)
        defer { client.socket.close() }
        #expect(Peer.isOwned(by: getuid(), client.socket))
        #expect(!Peer.isOwned(by: getuid() + 1, client.socket))
    }

    @Test func stoppingHangsUpOnEverybody() async throws {
        let server = try SocketServer(in: folder)
        var events = server.events.makeAsyncIterator()
        let client = try RawClient(folder)
        defer { client.socket.close() }
        _ = client.socket.write(try request())
        guard case .received(let connection, _) = await events.next() else { Issue.record("no request"); return }
        server.stop()
        server.stop()
        guard case .closed(connection.id) = await events.next() else { Issue.record("no end"); return }
        #expect(await events.next() == nil)
        #expect(await client.read() == acknowledgement)
        #expect(await connection.reply(Data("yes".utf8)) == .nothing)
    }

    /// With no descriptors left, say: it leaves the socket alone for a while, answers who waits already, and then takes the next.
    @Test func aMomentInWhichItCannotAcceptPasses() async throws {
        let shortage = Shortage()
        let server = try SocketServer(in: folder, limits: .init(), accept: shortage.accept)
        defer { server.stop() }
        var events = server.events.makeAsyncIterator()
        let early = try RawClient(folder)
        defer { early.socket.close() }
        _ = early.socket.write(try request("early"))
        guard case .received(let connection, _) = await events.next() else { Issue.record("no request"); return }
        shortage.begin()
        let late = try RawClient(folder)
        defer { late.socket.close() }
        _ = late.socket.write(try request("late"))
        #expect(await eventually { shortage.failures > 0 })
        #expect(await connection.reply(Data("yes".utf8)) == .complete)
        guard case .closed = await events.next() else { Issue.record("no end"); return }
        shortage.end()
        guard case .received(let next, let payload) = await events.next() else { Issue.record("it does not come back"); return }
        #expect(payload == Data("late".utf8))
        #expect(await next.reply(Data("yes".utf8)) == .complete)
    }

    /// A pause is no end: whoever stops it then leaves the folder free all the same, and it does not try without rest.
    @Test(arguments: [true, false])
    func canBeStoppedInAPause(isTold: Bool) async throws {
        let shortage = Shortage()
        shortage.begin()
        var server: SocketServer? = try SocketServer(in: folder, limits: .init(), accept: shortage.accept)
        let client = try RawClient(folder)
        defer { client.socket.close() }
        #expect(await eventually { shortage.failures > 0 })
        try await Task.sleep(for: .milliseconds(100))
        #expect(shortage.failures == 1)
        if isTold { server?.stop() }
        server = nil // without a word it ends as well
        #expect(await client.hasBeenHungUpOn())
        #expect(await eventually { (try? SocketServer(in: folder)) != nil })
    }

    @Test func goesOnWhenNobodyIsThereAfterAll() async throws {
        let server = try SocketServer(in: folder)
        defer { server.stop() }
        for _ in 0..<20 { try RawClient(folder).socket.close() }
        let client = try RawClient(folder)
        defer { client.socket.close() }
        _ = client.socket.write(try request())
        #expect(await client.read(6) == acknowledgement)
    }

    @Test func acceptTellsNobodyFromAFailure() throws {
        let listener = try Socket.listen(at: folder.socketPath, backlog: 1)
        guard case .nobody = listener.accept() else { Issue.record("somebody"); return }
        let client = try RawClient(folder)
        defer { client.socket.close() }
        guard case .failed = client.socket.accept() else { Issue.record("no failure"); return } // it does not listen
        guard case .socket(let accepted) = listener.accept() else { Issue.record("nobody"); return }
        accepted.close()
        listener.close()
    }
    @Test func aWriteTellsNoRoomFromNobody() throws {
        let listener = try Socket.listen(at: folder.socketPath, backlog: 1)
        defer { listener.close() }
        let client = try RawClient(folder)
        defer { client.socket.close() }
        guard case .socket(let accepted) = listener.accept() else { Issue.record("nobody"); return }
        while let count = client.socket.write(Data(count: 4096)), count > 0 {}
        #expect(client.socket.write(Data([1])) == 0)
        accepted.close()
        #expect(client.socket.write(Data([1])) == nil)
    }

    /// The runtime holds the task while it cancels it, and the queue needs the task to bring it what it waits for: to wait for the queue then is to wait for ever.
    @Test func aCancellationDoesNotWaitForTheQueue() async throws {
        let queue = HeldQueue(), server = try SocketServer(in: folder, limits: .init(), accept: queue.accept), replies = Mutex(0)
        let serving = Task {
            await server.serve { event in
                guard case .received(let connection, _) = event else { return }
                queue.arm()
                _ = try? RawClient(folder) // it holds the queue
                _ = await eventually { queue.isHeld }
                replies.withLock { $0 += 1 }
                _ = await connection.reply(Data("yes".utf8))
            }
        }
        let client = try RawClient(folder)
        defer { client.socket.close() }
        _ = client.socket.write(try request())
        #expect(await eventually { replies.withLock { $0 } == 1 })
        try await Task.sleep(for: .milliseconds(50)) // the reply is under way
        let isCancelled = Mutex(false)
        Thread.detachNewThread { // on its own: a test that hangs tells nothing
            serving.cancel()
            isCancelled.withLock { $0 = true }
        }
        let wasPrompt = await eventually { isCancelled.withLock { $0 } }
        queue.letGo()
        try #require(wasPrompt, "it waits for the queue")
        await serving.value
        #expect(await client.hasBeenHungUpOn())
    }

    /// A plugin is switched off and on again.
    @Test func whoeverServesNextFindsTheFolderFree() async throws {
        for round in 0..<200 {
            let server = try #require(try? SocketServer(in: folder), "round \(round)"), serving = Task { await server.serve { _ in } }
            if round % 2 == 0 { try await Task.sleep(for: .milliseconds(1)) }
            serving.cancel()
            await serving.value
        }
    }
}
