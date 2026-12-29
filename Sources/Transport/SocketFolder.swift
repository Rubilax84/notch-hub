import Darwin
import Foundation

/// The folder both sides meet in. Only its owner can enter it.
public struct SocketFolder: Sendable {
    public enum Failure: Error, Equatable {
        case cannotCreate, notAFolder, notOurs, openToOthers
        /// Another copy of the app is listening.
        case inUse
        case cannotLock
        /// Something that is not a socket stands in its place.
        case occupied
    }

    /// Short, since the path of a socket has room for 103 bytes.
    public static let standard = SocketFolder(
        URL.applicationSupportDirectory.appending(path: "NotchHub", directoryHint: .isDirectory)
    )

    /// Where every other program finds the hub: docs/clients.md.
    public static let clients = SocketFolder(URL.applicationSupportDirectory.appending(path: "NotchHub/clients", directoryHint: .isDirectory), socket: "hub.sock")

    /// Without a slash at the end, which would make `lstat` follow a link.
    private let path: String
    private let name: String

    public init(_ url: URL, socket name: String = "hook.sock") {
        var path = url.path(percentEncoded: false)
        while path.hasSuffix("/") { path.removeLast() }
        self.path = path
        self.name = name
    }

    var socketPath: String { path + "/" + name }
    private var lockPath: String { path + "/lock" }

    /// Something stands in its place, whatever it is.
    public var isThere: Bool {
        var facts = stat()
        return lstat(path, &facts) == 0
    }

    /// Makes the folder if there is none and refuses one that others could reach into.
    func prepare(for user: uid_t = getuid()) throws {
        guard mkdir(path, 0o700) == 0 || errno == EEXIST else { throw Failure.cannotCreate }
        var facts = stat()
        guard lstat(path, &facts) == 0, facts.st_mode & S_IFMT == S_IFDIR else { throw Failure.notAFolder }
        guard facts.st_uid == user else { throw Failure.notOurs }
        guard facts.st_mode & 0o777 == 0o700 else { throw Failure.openToOthers }
    }

    /// Held until the returned descriptor is closed or the process ends, however it ends.
    func lock() throws -> Int32 {
        let descriptor = open(lockPath, O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw Failure.cannotLock }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            let failure = errno == EWOULDBLOCK ? Failure.inUse : .cannotLock
            close(descriptor)
            throw failure
        }
        return descriptor
    }

    /// Only for the holder of the lock: what is there then belongs to a copy that has ended.
    func removeStaleSocket() throws {
        var facts = stat()
        guard lstat(socketPath, &facts) == 0 else { return }
        guard facts.st_mode & S_IFMT == S_IFSOCK else { throw Failure.occupied }
        unlink(socketPath)
    }
}
