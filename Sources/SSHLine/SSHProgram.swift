import Foundation
import RemoteHosts
import Synchronization

/// The `ssh` of this Mac, as the user has it in a terminal: with the same names, keys and jump hosts.
/// It reads no key and answers no question: where `ssh` would ask for something, it fails.
public final class SSHProgram: Sendable {
    /// Who the user is, and where `ssh` finds its helpers and the agent with the keys. The rest of our environment is nobody's business.
    private static let kept: Set = ["HOME", "USER", "PATH", "SSH_AUTH_SOCK", "TMPDIR"]

    private struct Line { weak var line: ProgramLine? }

    private let program: URL
    private let environment: [String: String]
    private let lines = Mutex<[Line]>([])
    /// Those to which the last connection said nothing. If it went through one that the user has open, that one may be dead, and so would be the next:
    /// `ssh` waits for it without end. To these it goes by a connection of its own.
    private let alone = Mutex<Set<RemoteHost>>([])

    public init(program: URL = URL(filePath: "/usr/bin/ssh"), environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.program = program
        self.environment = environment.filter { Self.kept.contains($0.key) }
    }

    /// `nil` when it cannot be started.
    func start(_ command: RemoteCommand, on host: RemoteHost, said: FileHandle? = nil) -> ProgramLine? {
        let isAlone = alone.withLock { $0.contains(host) }
        let arguments = SSHCommand(host, command, isAlone: isAlone).arguments
        guard let line = ProgramLine(program, arguments, environment: environment, said: said, tell: { [weak self] in self?.learn(from: $0, host, isAlone) })
        else { return nil }
        lines.withLock { lines in
            lines.removeAll { $0.line == nil }
            lines.append(Line(line: line))
        }
        return line
    }

    private func learn(from failure: ProgramLine.Failure, _ host: RemoteHost, _ wasAlone: Bool) {
        switch failure {
        case .silent: _ = alone.withLock { wasAlone ? $0.remove(host) : $0.insert(host).memberAfterInsert }
        // Whoever has to type a password gets in only by the connection they have opened.
        case .refused: if wasAlone { _ = alone.withLock { $0.remove(host) } }
        }
    }

    /// Ends all that is under way, for when the app ends.
    public func endAll() { lines.withLock { $0.forEach { $0.line?.kill() } } }
}
