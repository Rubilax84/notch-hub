import Darwin
import Foundation

/// A Unix socket that never blocks and never raises SIGPIPE. Whoever holds it closes it.
struct Socket {
    enum Failure: Error { case system(Int32), pathTooLong }
    enum Input: Equatable { case bytes(Data), nothingYet, ended }
    enum Accepted { case socket(Socket), nobody, failed }

    static let pieceSize = 65_536

    let descriptor: Int32

    private init(taking descriptor: Int32) throws {
        self.descriptor = descriptor
        var on: Int32 = 1
        guard fcntl(descriptor, F_SETFD, FD_CLOEXEC) == 0,
              fcntl(descriptor, F_SETFL, fcntl(descriptor, F_GETFL) | O_NONBLOCK) == 0,
              setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size)) == 0
        else {
            let reason = errno
            Darwin.close(descriptor)
            throw Failure.system(reason)
        }
    }

    static func connect(to path: String) throws -> Socket {
        try make(at: path, Darwin.connect)
    }

    /// The file is for its owner alone before anybody can connect.
    static func listen(at path: String, backlog: Int32) throws -> Socket {
        let socket = try make(at: path, Darwin.bind)
        guard chmod(path, 0o600) == 0, Darwin.listen(socket.descriptor, backlog) == 0 else {
            let reason = errno
            socket.close()
            throw Failure.system(reason)
        }
        return socket
    }

    private static func make(at path: String, _ join: (Int32, UnsafePointer<sockaddr>, socklen_t) -> Int32) throws -> Socket {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let fits = withUnsafeMutableBytes(of: &address.sun_path) { room in
            guard path.utf8.count < room.count else { return false }
            room.copyBytes(from: path.utf8)
            return true
        }
        guard fits else { throw Failure.pathTooLong }
        let descriptor = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { throw Failure.system(errno) }
        let socket = try Socket(taking: descriptor)
        let joined = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { join(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard joined == 0 else {
            let reason = errno
            socket.close()
            throw Failure.system(reason)
        }
        return socket
    }

    /// One that has left while it stood in the queue counts as nobody.
    func accept() -> Accepted {
        let descriptor = Darwin.accept(self.descriptor, nil, nil)
        guard descriptor >= 0 else {
            return [EWOULDBLOCK, EINTR, ECONNABORTED].contains(errno) ? .nobody : .failed
        }
        return (try? Socket(taking: descriptor)).map(Accepted.socket) ?? .nobody
    }

    func read() -> Input {
        var piece = [UInt8](repeating: 0, count: Self.pieceSize)
        let count = Darwin.read(descriptor, &piece, piece.count)
        if count > 0 { return .bytes(Data(piece.prefix(count))) }
        return count < 0 && [EWOULDBLOCK, EINTR].contains(errno) ? .nothingYet : .ended
    }

    /// How many bytes were taken, 0 when there is no room now, `nil` when the other side is gone.
    func write(_ bytes: Data) -> Int? {
        let count = bytes.withUnsafeBytes { Darwin.write(descriptor, $0.baseAddress, $0.count) }
        if count >= 0 { return count }
        return [EWOULDBLOCK, EINTR].contains(errno) ? 0 : nil
    }

    func close() { Darwin.close(descriptor) }
}
