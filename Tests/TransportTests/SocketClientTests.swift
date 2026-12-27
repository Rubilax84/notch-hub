import Foundation
import Testing
import TestSupport
@testable import Transport

private extension Socket {
    func waitForBytes() {
        var entry = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
        _ = poll(&entry, 1, 3000)
        _ = read()
    }
}

@Suite(.timeLimit(.minutes(1)))
struct SocketClientTests {
    private let scratch: ScratchFolder
    private let folder: SocketFolder

    init() throws {
        scratch = try ScratchFolder()
        folder = SocketFolder(scratch.url)
    }

    private func client(_ requirement: String? = nil, acknowledgement: Int = 300, reply: Int = 5000) throws -> SocketClient {
        let requirement = try #require(CodeRequirement(try requirement ?? ownRequirement()))
        return SocketClient(in: folder, trusting: requirement, limits: .init(acknowledgement: .milliseconds(acknowledgement), reply: .milliseconds(reply)))
    }

    /// Asks away from the threads that the tests run on, since asking blocks.
    private func ask(_ client: SocketClient, _ request: Data = Data("ask".utf8)) async -> Result<Data, any Error> {
        await withCheckedContinuation { continuation in
            Thread.detachNewThread { continuation.resume(returning: Result { try client.ask(request) }) }
        }
    }

    /// A server that takes one client and does what it is told, however wrong.
    private func rawServer(_ serve: @escaping @Sendable (Socket) -> Void) throws {
        let listener = try Socket.listen(at: folder.socketPath, backlog: 1)
        Thread.detachNewThread {
            for _ in 0..<3000 {
                if case .socket(let socket) = listener.accept() { serve(socket); socket.close(); break }
                usleep(1000)
            }
            listener.close()
        }
    }

    @Test(arguments: [3, Frame.payloadLimit])
    func getsTheAnswer(size: Int) async throws {
        let server = try SocketServer(in: folder)
        defer { server.stop() }
        let request = Data(repeating: 7, count: size)
        let answering = Task {
            for await case .received(let connection, let payload) in server.events {
                #expect(payload == request)
                _ = await connection.reply(Data("yes".utf8))
            }
        }
        #expect(try await ask(client(), request).get() == Data("yes".utf8))
        server.stop()
        await answering.value
    }

    @Test func nobodyListens() async throws {
        #expect(await failure(try client()) == .notListening)
        try Socket.listen(at: folder.socketPath, backlog: 1).close()
        #expect(await failure(try client()) == .notListening) // only the file is left
    }

    @Test func aStrangerGetsNotOneByte() async throws {
        let listener = try Socket.listen(at: folder.socketPath, backlog: 1)
        defer { listener.close() }
        #expect(await failure(try client(foreignRequirement)) == .untrusted)
        // Whatever it had sent would still be there to read.
        let accepted = accept(listener.descriptor, nil, nil)
        defer { close(accepted) }
        var byte: UInt8 = 0
        #expect(accepted >= 0 && recv(accepted, &byte, 1, 0) == 0)
    }

    @Test(arguments: [3, Frame.payloadLimit])
    func aFrozenServerIsGivenUpInTime(size: Int) async throws {
        // It listens, but never accepts: that is all a client sees of a stopped process.
        let listener = try Socket.listen(at: folder.socketPath, backlog: 1)
        defer { listener.close() }
        let began = ContinuousClock.now
        #expect(await failure(try client(acknowledgement: 100), Data(count: size)) == .late)
        #expect(ContinuousClock.now - began < .seconds(2))
    }

    @Test func aServerThatFreezesAfterItsAcknowledgementIsGivenUp() async throws {
        let server = try SocketServer(in: folder)
        defer { server.stop() }
        let began = ContinuousClock.now
        #expect(await failure(try client(reply: 100)) == .late)
        #expect(ContinuousClock.now - began < .seconds(2))
    }

    /// Each stands for a server that dies or misbehaves at another moment.
    @Test(arguments: [
        ([] as [UInt8], SocketClient.Failure.hungUp),
        ([1, 2, 0], .hungUp),
        ([1, 2, 0, 0, 0, 0], .hungUp),
        ([1, 2, 0, 0, 0, 0, 1, 3, 0, 0, 0, 3, 121], .hungUp),        // an answer cut short
        ([1, 3, 0, 0, 0, 1, 121], .unexpected),                      // no acknowledgement
        ([1, 2, 0, 0, 0, 0, 1, 2, 0, 0, 0, 0], .unexpected),         // no answer
    ])
    func aBrokenConversationGivesNoAnswer(said: [UInt8], expected: SocketClient.Failure) async throws {
        try rawServer { socket in
            socket.waitForBytes()
            _ = socket.write(Data(said))
        }
        #expect(await failure(try client()) == expected)
    }

    @Test(arguments: [
        ([2, 2, 0, 0, 0, 0] as [UInt8], Frame.Failure.wrongVersion),
        ([1, 2, 0, 0, 0, 0, 1, 3, 0, 0, 0, 0], .wrongPayload),       // an empty answer
        ([1, 2, 0, 0, 0, 0, 1, 3, 255, 0, 0, 0], .tooLarge),
    ])
    func aBadFrameGivesNoAnswer(said: [UInt8], expected: Frame.Failure) async throws {
        try rawServer { socket in
            socket.waitForBytes()
            _ = socket.write(Data(said))
        }
        let result = await ask(try client())
        #expect(throws: expected) { try result.get() }
    }

    @Test func aServerThatHangsUpDuringTheRequest() async throws {
        try rawServer { _ in }
        #expect(await failure(try client(), Data(count: Frame.payloadLimit)) == .hungUp)
    }

    @Test(arguments: [0, Frame.payloadLimit + 1])
    func aRequestThatFitsNoFrameIsNotSent(size: Int) async throws {
        let result = await ask(try client(), Data(count: size))
        #expect(throws: Frame.Failure.self) { try result.get() }
    }

    private func failure(_ client: SocketClient, _ request: Data = Data("ask".utf8)) async -> SocketClient.Failure? {
        guard case .failure(let error) = await ask(client, request) else { return nil }
        return error as? SocketClient.Failure
    }
}

struct CodeRequirementTests {
    @Test func readsOnlyARealRequirement() throws {
        let scratch = try ScratchFolder()
        let file = scratch.file("requirement.txt")
        #expect(CodeRequirement(contentsOf: file) == nil)
        for text in ["", "\n", "cdhash", #"cdhash H"12""#, "anything goes"] {
            try text.write(to: file, atomically: true, encoding: .utf8)
            #expect(CodeRequirement(contentsOf: file) == nil, "\(text)")
        }
        try Data([0xFF, 0xFE, 0]).write(to: file)
        #expect(CodeRequirement(contentsOf: file) == nil)
        try (ownRequirement() + "\n").write(to: file, atomically: true, encoding: .utf8)
        #expect(CodeRequirement(contentsOf: file) != nil)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        #expect(CodeRequirement(contentsOf: file) == nil)
    }

    @Test func aSocketWithNobodyAtTheOtherEndMeetsNothing() throws {
        let scratch = try ScratchFolder()
        let listener = try Socket.listen(at: SocketFolder(scratch.url).socketPath, backlog: 1)
        defer { listener.close() }
        #expect(try #require(CodeRequirement(ownRequirement())).isMet(by: listener) == false)
    }
}
