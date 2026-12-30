import Foundation
@testable import RemoteHosts
import Synchronization
import Transport

/// A line of which the test holds the other end.
final class FakeLine: RemoteLine {
    private struct State {
        var pieces: [Data] = []
        var reader: CheckedContinuation<Data?, Never>?
        var sent = Data()
        var takes = WriteOutcome.complete
        var isOver = false
        var isGivenUp = false
        var ended: LineEnding?
        var watcher: CheckedContinuation<LineEnding, Never>?
    }

    private let state = Mutex(State())

    // MARK: What the hub sees

    func read() async -> Data? {
        await withCheckedContinuation { reader in
            state.withLock { state in
                if state.isOver { return reader.resume(returning: nil) }
                if state.pieces.isEmpty { state.reader = reader } else { reader.resume(returning: state.pieces.removeFirst()) }
            }
        }
    }

    func send(_ bytes: Data) -> WriteOutcome {
        state.withLock { state in
            guard !state.isOver else { return .nothing }
            if state.takes == .complete { state.sent += bytes }
            return state.takes
        }
    }

    func end() { state.withLock { Self.hangUp(&$0) } }

    func giveUp() {
        state.withLock { state in
            state.isGivenUp = true
            Self.hangUp(&state)
        }
    }

    func ending() async -> LineEnding {
        await withCheckedContinuation { watcher in
            state.withLock { state in
                if let ended = state.ended { watcher.resume(returning: ended) } else { state.watcher = watcher }
            }
        }
    }

    private static func hangUp(_ state: inout State) {
        state.isOver = true
        state.reader?.resume(returning: nil)
        state.reader = nil
    }

    // MARK: What the server does

    func bring(_ piece: Data) {
        state.withLock { state in
            guard let reader = state.reader else { return state.pieces.append(piece) }
            state.reader = nil
            reader.resume(returning: piece)
        }
    }

    /// The first words of a helper, the newest one if nothing else is said.
    func begin(_ number: String = "\(HelperStart.newest)", greeting: String = "") {
        bring(Data("\(greeting)\nnotch-hub:helper=\(number)\n".utf8) + RemoteFrame(kind: .hello, payload: Data("/home/dev".utf8)).bytes!)
    }

    func bring(_ kind: RemoteFrame.Kind, _ id: Data = RemoteFrame.nobody, _ payload: String = "") {
        bring(RemoteFrame(kind: kind, id: id, payload: Data(payload.utf8)).bytes!)
    }

    func stop(_ ending: LineEnding = .unreached(nil)) {
        state.withLock { state in
            Self.hangUp(&state)
            state.ended = ending
            state.watcher?.resume(returning: ending)
            state.watcher = nil
        }
    }

    /// From now on what is sent is taken in part, or not at all.
    func jam(_ outcome: WriteOutcome) { state.withLock { $0.takes = outcome } }

    var isOver: Bool { state.withLock { $0.isOver } }
    var isGivenUp: Bool { state.withLock { $0.isGivenUp } }

    /// Something was brought and not read yet, or whoever reads is still busy with the last piece.
    var hasNews: Bool { state.withLock { !$0.pieces.isEmpty || $0.reader == nil } }

    /// All it was sent but signs of life.
    var sent: [RemoteFrame] { everything.filter { $0.kind != .alive } }
    var signs: Int { everything.count { $0.kind == .alive } }

    private var everything: [RemoteFrame] {
        var parser = RemoteFrameParser(), frames: [RemoteFrame] = []
        parser.append(state.withLock { $0.sent })
        while let frame = try? parser.next() { frames.append(frame) }
        return frames
    }
}

extension Data {
    /// An id as the helper makes it.
    static func id(_ number: UInt8) -> Data { Data(repeating: number, count: RemoteFrame.idSize) }
}
