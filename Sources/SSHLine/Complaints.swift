import Foundation
import RemoteHosts

/// What a program complains of. All of it is taken, or the program would wait for ever, and only the end is kept, for as long as the program runs.
/// Of what comes without end no more is taken: a server can have `ssh` say as much as the line carries.
final class Complaints: @unchecked Sendable {
    static let most = 4096
    /// As much as of all else it says: `FrameReader`.
    static let mostInAMinute = 64 * 1_048_576

    let pipe = Pipe()
    private let queue = DispatchQueue(label: "NotchHub.Complaints", qos: .utility)
    private let news: any DispatchSourceRead
    /// Confined to `queue`.
    private var last = Data()
    private var allowance: Allowance
    private var tooMuch: (@Sendable () -> Void)?

    init(mostInAMinute: Int = mostInAMinute) {
        allowance = Allowance(mostInAMinute, from: .now)
        let end = pipe.fileHandleForReading
        _ = fcntl(end.fileDescriptor, F_SETFL, O_NONBLOCK)
        _ = fcntl(end.fileDescriptor, F_SETFD, FD_CLOEXEC)
        news = DispatchSource.makeReadSource(fileDescriptor: end.fileDescriptor, queue: queue)
        news.setEventHandler { [weak self] in self?.take() }
        news.setCancelHandler { _ = end } // stays open until then
        news.activate()
    }

    deinit { news.cancel() }

    /// Calls `act` once, when it is too much.
    func whenTooMuch(_ act: @escaping @Sendable () -> Void) { queue.async { self.tooMuch = act } }

    /// The last of it. For when the program has ended: nothing is taken after that.
    func end() -> String {
        queue.sync {
            take()
            news.cancel()
            return String(decoding: last, as: UTF8.self)
        }
    }

    /// One piece at a time: a program that never stops must not keep anybody here.
    private func take() {
        var piece = [UInt8](repeating: 0, count: 65_536)
        let count = read(pipe.fileHandleForReading.fileDescriptor, &piece, piece.count)
        if count > 0 { last = Data((last + piece[..<count]).suffix(Self.most)) }
        if count == 0 { news.cancel() }
        if count > 0, !allowance.take(count, at: .now) {
            news.cancel()
            tooMuch?()
            tooMuch = nil
        }
    }
}
