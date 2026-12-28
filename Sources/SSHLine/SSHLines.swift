import Foundation
import RemoteHosts

/// Reaches other computers by the `ssh` of this Mac, as the user does in a terminal: by the same names, keys and jump hosts.
/// It reads no key and answers no question: where `ssh` would ask for something, it fails.
public struct SSHLines: RemoteLines {
    /// Who the user is, and where `ssh` finds its helpers and the agent with the keys. The rest of our environment is nobody's business.
    private static let kept: Set = ["HOME", "USER", "PATH", "SSH_AUTH_SOCK", "TMPDIR"]

    private let program: URL
    private let environment: [String: String]

    public init(program: URL = URL(filePath: "/usr/bin/ssh"), environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.program = program
        self.environment = environment.filter { Self.kept.contains($0.key) }
    }

    public func open(to host: RemoteHost) -> (any RemoteLine)? {
        ProgramLine(program, SSHCommand(host, SSHCommand.bridge).arguments, environment: environment)
    }
}
