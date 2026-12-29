import Foundation

/// What a program complains of. All of it is taken, or the program would wait for ever, and only the end is kept, for as long as the program runs.
final class Complaints: @unchecked Sendable {
    static let most = 4096

    let pipe = Pipe()
    private let queue = DispatchQueue(label: "NotchHub.Complaints", qos: .utility)
    private let news: any DispatchSourceRead
    /// Confined to `queue`.
    private var last = Data()

    init() {
        let end = pipe.fileHandleForReading
        _ = fcntl(end.fileDescriptor, F_SETFL, O_NONBLOCK)
        _ = fcntl(end.fileDescriptor, F_SETFD, FD_CLOEXEC)
        news = DispatchSource.makeReadSource(fileDescriptor: end.fileDescriptor, queue: queue)
        news.setEventHandler { [weak self] in self?.take() }
        news.setCancelHandler { _ = end } // stays open until then
        news.activate()
    }

    deinit { news.cancel() }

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
    }
}
