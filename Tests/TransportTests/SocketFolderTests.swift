import Foundation
import Testing
import TestSupport
@testable import Transport

struct SocketFolderTests {
    private let scratch: ScratchFolder

    init() throws { scratch = try ScratchFolder() }

    private func mode(_ path: String) -> Int? {
        (try? FileManager.default.attributesOfItem(atPath: path))?[.posixPermissions] as? Int
    }

    @Test func makesAFolderForItsOwnerAlone() throws {
        let url = scratch.file("new")
        try SocketFolder(url).prepare()
        #expect(mode(url.path) == 0o700)
        try SocketFolder(url).prepare() // and takes it as it is the next time
    }

    @Test func theStandardFolderHasRoomForASocketsPath() {
        #expect(SocketFolder.standard.socketPath.hasSuffix("/Library/Application Support/NotchHub/hook.sock"))
        #expect(SocketFolder.standard.socketPath.utf8.count <= 103)
    }

    @Test func refusesAFolderThatCannotBeTrusted() throws {
        #expect(throws: SocketFolder.Failure.cannotCreate) { try SocketFolder(scratch.file("no/where")).prepare() }

        try Data().write(to: scratch.file("file"))
        #expect(throws: SocketFolder.Failure.notAFolder) { try SocketFolder(scratch.file("file")).prepare() }

        let link = scratch.file("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: scratch.url)
        #expect(throws: SocketFolder.Failure.notAFolder) { try SocketFolder(link.appending(path: "/", directoryHint: .isDirectory)).prepare() }

        #expect(throws: SocketFolder.Failure.notOurs) { try SocketFolder(scratch.url).prepare(for: getuid() + 1) }
    }

    @Test(arguments: [0o755, 0o701, 0o770, 0o500])
    func refusesAFolderWithOtherRights(rights: Int) throws {
        let url = scratch.file("open")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false, attributes: [.posixPermissions: rights])
        #expect(throws: SocketFolder.Failure.openToOthers) { try SocketFolder(url).prepare() }
        #expect(throws: SocketFolder.Failure.openToOthers) { try SocketServer(in: SocketFolder(url)) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: url.path).isEmpty)
    }

    @Test func aLinkInPlaceOfTheLockIsNotFollowed() throws {
        try FileManager.default.createSymbolicLink(at: scratch.file("lock"), withDestinationURL: scratch.file("target"))
        #expect(throws: SocketFolder.Failure.cannotLock) { try SocketFolder(scratch.url).lock() }
    }

    @Test func somethingElseInPlaceOfTheSocketIsLeftAlone() throws {
        try Data("mine".utf8).write(to: scratch.file("hook.sock"))
        #expect(throws: SocketFolder.Failure.occupied) { try SocketServer(in: SocketFolder(scratch.url)) }
        #expect(try Data(contentsOf: scratch.file("hook.sock")) == Data("mine".utf8))
        // A failed start gives the lock back.
        try FileManager.default.removeItem(at: scratch.file("hook.sock"))
        try SocketServer(in: SocketFolder(scratch.url)).stop()
    }

    @Test func replacesTheSocketOfACopyThatWasKilled() throws {
        let folder = SocketFolder(scratch.url)
        let dead = try Socket.listen(at: folder.socketPath, backlog: 1)
        dead.close() // its file stays, as after a kill
        let server = try SocketServer(in: folder)
        defer { server.stop() }
        try Socket.connect(to: folder.socketPath).close()
        #expect(mode(folder.socketPath) == 0o600)
        #expect(mode(scratch.file("lock").path) == 0o600)
    }

    @Test func aSecondCopyIsTurnedAwayAndTheFirstWorksOn() async throws {
        let folder = SocketFolder(scratch.url)
        let first = try SocketServer(in: folder)
        for _ in 0..<2 {
            #expect(throws: SocketFolder.Failure.inUse) { try SocketServer(in: folder) }
        }
        try Socket.connect(to: folder.socketPath).close()
        first.stop()
        #expect(await eventually { !FileManager.default.fileExists(atPath: folder.socketPath) })
        var next: SocketServer?
        #expect(await eventually { next = try? SocketServer(in: folder); return next != nil })
        next?.stop()
    }

    @Test func aServerNobodyHoldsStops() async throws {
        let folder = SocketFolder(scratch.url)
        var server: SocketServer? = try SocketServer(in: folder)
        var events = try #require(server?.events).makeAsyncIterator()
        server = nil
        #expect(await events.next() == nil)
        #expect(await eventually { !FileManager.default.fileExists(atPath: folder.socketPath) })
    }

    @Test func aPathTooLongForASocketFails() throws {
        let long = scratch.file(String(repeating: "a", count: 103))
        #expect(throws: Socket.Failure.self) { try SocketServer(in: SocketFolder(long)) }
    }
}
