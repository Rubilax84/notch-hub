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

    public init(program: URL = URL(filePath: "/usr/bin/ssh"), environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.program = program
        self.environment = environment.filter { Self.kept.contains($0.key) }
    }

    /// `nil` when it cannot be started.
    func start(_ command: RemoteCommand, on host: RemoteHost, said: FileHandle? = nil) -> ProgramLine? {
        guard let line = ProgramLine(program, SSHCommand(host, command).arguments, environment: environment, said: said) else { return nil }
        lines.withLock { lines in
            lines.removeAll { $0.line == nil }
            lines.append(Line(line: line))
        }
        return line
    }

    /// Ends all that is under way, for when the app ends.
    public func endAll() { lines.withLock { $0.forEach { $0.line?.kill() } } }
}
