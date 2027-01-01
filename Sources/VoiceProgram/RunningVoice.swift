import Foundation
import Synchronization
import VoiceTalk

/// One `notch-voice` from its start to its end.
final class RunningVoice: Sendable {
    /// To leave by itself. It needs a few hundredths of a second to fade.
    private static let grace = DispatchTimeInterval.seconds(1)

    let id = UUID()
    /// What it says, until it has ended or says what nobody understands.
    let answers: AsyncStream<VoiceAnswer>
    private let process = Process()
    private let input: Mutex<FileHandle?>
    private let news: any DispatchSourceRead

    /// All that it gets for an environment. macOS keeps large pieces of memory that were given back for the next one that asks; of loading the model
    /// 240 MB would stay so for as long as it runs, and it never needs them again.
    private static let environment = ["MallocLargeCache": "0"]

    /// `nil` when it cannot be started. It gets nothing of our environment, and what it complains of is not read.
    init?(_ program: URL, _ arguments: [String]) {
        let into = Pipe(), out = Pipe(), said = out.fileHandleForReading
        for end in [into.fileHandleForWriting, said] {
            _ = fcntl(end.fileDescriptor, F_SETFL, O_NONBLOCK)
            _ = fcntl(end.fileDescriptor, F_SETFD, FD_CLOEXEC) // in the hands of another program it would never be closed
        }
        _ = fcntl(into.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        input = Mutex(into.fileHandleForWriting)
        process.executableURL = program
        process.arguments = arguments
        process.environment = Self.environment
        process.standardInput = into
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice

        let (answers, teller) = AsyncStream.makeStream(of: VoiceAnswer.self)
        self.answers = answers
        news = DispatchSource.makeReadSource(fileDescriptor: said.fileDescriptor, queue: DispatchQueue(label: "NotchHub.RunningVoice"))
        nonisolated(unsafe) var lines = VoiceLines() // only on that queue
        news.setEventHandler { [news] in if !Self.read(said, &lines, teller) { news.cancel() } }
        news.setCancelHandler {
            teller.finish()
            _ = said // stays open until then
        }
        news.activate()
        guard (try? process.run()) != nil else {
            news.cancel()
            return nil
        }
    }

    deinit { leave() }

    /// Whether the program could take it. Never waits.
    func say(_ request: VoiceRequest) -> Bool {
        let line = VoiceLines.line(request)
        return input.withLock { input in
            guard let input else { return false }
            return line.withUnsafeBytes { write(input.fileDescriptor, $0.baseAddress, $0.count) } == line.count
        }
    }

    /// Has it stop what it does and end by itself. One that does not is ended.
    func leave() {
        let wasOpen = input.withLock { input in
            defer { input = nil }
            try? input?.close()
            return input != nil
        }
        guard wasOpen else { return }
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.grace) { [process] in
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
    }

    /// Whether there may be more.
    private static func read(_ said: FileHandle, _ lines: inout VoiceLines, _ teller: AsyncStream<VoiceAnswer>.Continuation) -> Bool {
        var piece = [UInt8](repeating: 0, count: 4096)
        let count = Darwin.read(said.fileDescriptor, &piece, piece.count)
        guard count > 0 else { return count < 0 && (errno == EAGAIN || errno == EINTR) }
        guard let whole = try? lines.take(Data(piece[..<count])) else { return false }
        for line in whole {
            guard let answer = try? JSONDecoder().decode(VoiceAnswer.self, from: line) else { return false }
            teller.yield(answer)
        }
        return true
    }
}
