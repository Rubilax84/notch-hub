@testable import ClaudeAdapter
@testable import HookRequests
import Core
import Foundation
import Testing
import TestSupport
@testable import Transport

/// What the broker relies on, held against the channel to a real socket and against the fake of the broker's tests.
@Suite(.timeLimit(.minutes(1)))
struct ReplyChannelContractTests {
    enum Kind: CaseIterable { case real, fake }

    /// Runs with a fresh channel whose asker is there and waits.
    private func withChannel(_ kind: Kind, _ check: (any ReplyChannel) async throws -> Void) async throws {
        guard kind == .real else { return try await check(FakeReply()) }
        let scratch = try ScratchFolder()
        let folder = SocketFolder(scratch.url)
        let server = try SocketServer(in: folder)
        defer { server.stop() }
        let asker = try Socket.connect(to: folder.socketPath)
        defer { asker.close() }
        _ = asker.write(try Frame(.request, Data("ask".utf8)).bytes)
        var events = server.events.makeAsyncIterator()
        guard case .received(let connection, _) = await events.next() else { Issue.record("no request"); return }
        try await check(HookReplyChannel(connection: connection, dialect: ClaudeDialect()))
    }

    @Test(arguments: Kind.allCases)
    func sendsOnce(kind: Kind) async throws {
        try await withChannel(kind) { channel in
            #expect(await channel.send(.allow) == .sent)
            #expect(await channel.send(.deny) == .gone)
            channel.release()
            #expect(await channel.send(.allow) == .gone)
        }
    }

    @Test(arguments: Kind.allCases)
    func sendsNothingOnceReleased(kind: Kind) async throws {
        try await withChannel(kind) { channel in
            channel.release()
            channel.release()
            #expect(await channel.send(.allow) == .gone)
        }
    }
}
