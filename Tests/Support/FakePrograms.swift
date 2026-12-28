import Foundation
import SystemWatch

/// Processes that are only told of, and may change while somebody looks on.
public final class FakePrograms: RunningPrograms, @unchecked Sendable {
    private let lock = NSLock()
    private var list: [(program: RunningProgram, name: String, files: [URL])] = []

    public init() {}

    public func start(_ name: String, _ program: RunningProgram, holding files: [URL] = []) { lock.withLock { list.append((program, name, files)) } }
    public func end(_ id: Int32) { lock.withLock { list.removeAll { $0.program.id == id } } }

    public func running(_ name: String) -> [RunningProgram] { lock.withLock { list.filter { $0.name == name }.map(\.program) } }
    public func openFiles(of processID: Int32) -> [URL] { lock.withLock { list.filter { $0.program.id == processID }.flatMap(\.files) } }
}

/// A folder of its own, gone at the end.
public final class ScratchHome {
    public let url = FileManager.default.temporaryDirectory.withoutLinks.appending(path: "home-\(UUID().uuidString)", directoryHint: .isDirectory)
    public init() throws { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: url) }

    @discardableResult
    public func write(_ path: String, _ text: String = "") throws -> URL {
        let file = url.appending(path: path, directoryHint: .notDirectory)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
        return file
    }

    public func append(_ text: String, to file: URL) throws {
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(text.utf8))
    }
}
