import Foundation
import RemoteHosts
import Synchronization
import Transport

/// A line through a program that passes on what it is given and prints what comes back, as `ssh` does.
/// The program ends with it. Of what it complains of only an `Obstacle` is made: the words could be private.
final class ProgramLine: RemoteLine, @unchecked Sendable {
    /// To end by itself, once nothing more is said to it.
    private static let grace = DispatchTimeInterval.seconds(1)
    private static let mostAtOnce = 65_536
    /// `ssh` keeps it for failures of its own.
    private static let sshFailed: Int32 = 255

    private let process = Process()
    /// `nil` once we have hung up, and where all was said at the start.
    private let input: Mutex<FileHandle?>
    private let output: FileHandle
    private let complaints = Complaints()

    // From here on confined to `queue`.
    private let queue = DispatchQueue(label: "NotchHub.ProgramLine", qos: .userInitiated)
    private var reader: CheckedContinuation<Data?, Never>?
    private var news: (any DispatchSourceRead)?
    private var isOver = false
    private var ended: LineEnding?
    private var watchers: [CheckedContinuation<LineEnding, Never>] = []

    /// `nil` when it cannot be started. With `said`, an open file, the program reads that and nothing else.
    init?(_ program: URL, _ arguments: [String], environment: [String: String], said: FileHandle? = nil) {
        let into = said == nil ? Pipe() : nil, out = Pipe(), ours = into?.fileHandleForWriting
        input = Mutex(ours)
        output = out.fileHandleForReading
        process.executableURL = program
        process.arguments = arguments
        process.environment = environment
        process.standardInput = said ?? into
        process.standardOutput = out
        process.standardError = complaints.pipe
        for end in [ours, output].compactMap(\.self) {
            _ = fcntl(end.fileDescriptor, F_SETFL, O_NONBLOCK)
            _ = fcntl(end.fileDescriptor, F_SETFD, FD_CLOEXEC) // in the hands of another program it would never be closed
        }
        if let ours { _ = fcntl(ours.fileDescriptor, F_SETNOSIGPIPE, 1) }
        process.terminationHandler = { [weak self] process in self?.hasEnded(process) }
        guard (try? process.run()) != nil else { return nil }
    }

    /// Without a word more from us it ends by itself.
    deinit { try? input.withLock { $0 }?.close() }

    func read() async -> Data? {
        await withCheckedContinuation { reader in queue.async { self.give(reader) } }
    }

    func send(_ bytes: Data) -> WriteOutcome {
        input.withLock { input in
            guard let input else { return .nothing }
            var count = 0
            repeat { count = bytes.withUnsafeBytes { write(input.fileDescriptor, $0.baseAddress, $0.count) } } while count < 0 && errno == EINTR
            return count == bytes.count ? .complete : count > 0 ? .partial : .nothing
        }
    }

    func end() {
        input.withLock { input in
            try? input?.close()
            input = nil
        }
        queue.async { [self] in
            guard !isOver else { return }
            isOver = true
            news?.cancel()
            reader?.resume(returning: nil)
            reader = nil
            queue.asyncAfter(deadline: .now() + Self.grace) { [process] in
                if process.isRunning { process.terminate() }
            }
        }
    }

    /// At once and without waiting, for when the app ends.
    func kill() { if process.isRunning { process.terminate() } }

    func ending() async -> LineEnding {
        await withCheckedContinuation { watcher in
            queue.async { [self] in
                if let ended { watcher.resume(returning: ended) } else { watchers.append(watcher) }
            }
        }
    }

    private func give(_ reader: CheckedContinuation<Data?, Never>) {
        guard !isOver else { return reader.resume(returning: nil) }
        var piece = [UInt8](repeating: 0, count: Self.mostAtOnce), count = 0
        repeat { count = Darwin.read(output.fileDescriptor, &piece, piece.count) } while count < 0 && errno == EINTR
        if count > 0 { return reader.resume(returning: Data(piece[..<count])) }
        // Another program may have the other end and keep it open. When this one has ended, all it has said is there.
        guard count < 0, errno == EAGAIN, ended == nil else { return reader.resume(returning: nil) }
        self.reader = reader
        waitForMore()
    }

    private func waitForMore() {
        let news = DispatchSource.makeReadSource(fileDescriptor: output.fileDescriptor, queue: queue)
        news.setEventHandler { [weak self] in self?.lookAgain() }
        news.setCancelHandler { [output] in _ = output } // stays open until then
        self.news = news
        news.activate()
    }

    private func lookAgain() {
        news?.cancel()
        news = nil
        guard let reader else { return }
        self.reader = nil
        give(reader)
    }

    private func hasEnded(_ process: Process) {
        let code = process.terminationReason == .exit ? process.terminationStatus : Self.sshFailed
        let complaint = complaints.end()
        queue.async { [self] in
            let ending = code == Self.sshFailed ? LineEnding.unreached(Obstacle(complaint: complaint)) : .ended(code: code)
            ended = ending
            watchers.forEach { $0.resume(returning: ending) }
            watchers = []
            lookAgain()
        }
    }
}
