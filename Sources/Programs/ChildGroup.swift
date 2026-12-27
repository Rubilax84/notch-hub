import Darwin
import Foundation

/// A program that was started at the head of a process group of its own, so that all it starts can be ended with it,
/// whether it stays in the group or not.
/// `Process` cannot do that. Used by one thread at a time.
final class ChildGroup {
    let id: pid_t
    let output: Int32
    private let input: Int32?
    private(set) var printed = Data()
    private var status: Int32?
    private var descendants: Descendants

    /// `nil` when it cannot be started.
    init?(_ program: URL, _ arguments: [String], environment: [String: String], folder: URL, input text: Data?) {
        guard let out = Self.pipe() else { return nil }
        let into = text == nil ? nil : Self.pipe()
        let theirs = [out.write, into?.read].compactMap { $0 }
        defer { theirs.forEach { close($0) } }

        var actions: posix_spawn_file_actions_t?, attributes: posix_spawnattr_t?
        posix_spawn_file_actions_init(&actions)
        posix_spawnattr_init(&attributes)
        defer {
            posix_spawn_file_actions_destroy(&actions)
            posix_spawnattr_destroy(&attributes)
        }
        posix_spawn_file_actions_addchdir(&actions, folder.path(percentEncoded: false))
        if let into {
            posix_spawn_file_actions_adddup2(&actions, into.read, 0)
        } else {
            posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
        }
        posix_spawn_file_actions_adddup2(&actions, out.write, 1)
        posix_spawn_file_actions_addopen(&actions, 2, "/dev/null", O_WRONLY, 0)
        // A group of its own, no other file of ours, and no signal that we have switched off.
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK))
        posix_spawnattr_setpgroup(&attributes, 0)
        var all = sigset_t(), none = sigset_t()
        sigfillset(&all)
        sigemptyset(&none)
        posix_spawnattr_setsigdefault(&attributes, &all)
        posix_spawnattr_setsigmask(&attributes, &none)

        let path = program.path(percentEncoded: false)
        var words = ([path] + arguments).map { strdup($0) } + [nil]
        var settings = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer { (words + settings).forEach { free($0) } }
        var child: pid_t = 0
        guard posix_spawn(&child, path, &actions, &attributes, &words, &settings) == 0 else {
            close(out.read)
            if let into { close(into.write) }
            return nil
        }
        id = child
        descendants = Descendants(of: child, in: folder)
        output = out.read
        input = into?.write
        _ = fcntl(output, F_SETFL, O_NONBLOCK)
        if let input, let text {
            _ = fcntl(input, F_SETFL, O_NONBLOCK) // one that does not listen must not hold us
            _ = text.withUnsafeBytes { write(input, $0.baseAddress, $0.count) }
        }
    }

    deinit {
        end()
        close(output)
        if let input { close(input) }
    }

    /// Adds what is there now to `printed`, and does not wait for more.
    func read(atMost most: Int) {
        var piece = [UInt8](repeating: 0, count: 65_536)
        while printed.count < most {
            let count = Darwin.read(output, &piece, piece.count)
            if count < 0, errno == EINTR { continue }
            guard count > 0 else { return }
            printed.append(contentsOf: piece[..<count])
        }
    }

    /// Kills whatever is left of all that it has started and tells how its head ended: 0 when all was well.
    @discardableResult
    func end() -> Int32 {
        if let status { return status }
        killDescendants() // while whoever is over in between is still known
        killpg(id, SIGKILL)
        // Whatever it was just about to start has escaped that, and is in the group now that its head is dead for certain.
        // The head is not yet let go: until then no other process can be given its id.
        var dead = siginfo_t()
        while waitid(P_PID, id_t(id), &dead, WEXITED | WNOWAIT) < 0, errno == EINTR {}
        killpg(id, SIGKILL)
        killDescendants()
        var ended: Int32 = 0
        while waitpid(id, &ended, 0) < 0, errno == EINTR {}
        status = ended
        return ended
    }

    /// Until there is nobody new among them. One that starts others faster than they are killed is given up at last.
    private func killDescendants() {
        for _ in 0..<100 {
            let more = descendants.more()
            if more.isEmpty { return }
            more.forEach { kill($0, SIGKILL) }
        }
    }

    /// Neither end is handed on to another program that is started meanwhile.
    private static func pipe() -> (read: Int32, write: Int32)? {
        var ends: [Int32] = [0, 0]
        guard Darwin.pipe(&ends) == 0 else { return nil }
        ends.forEach { _ = fcntl($0, F_SETFD, FD_CLOEXEC) }
        return (ends[0], ends[1])
    }
}
