import RemoteHosts

/// Lines to the helpers on other computers.
public struct SSHLines: RemoteLines {
    private let ssh: SSHProgram
    public init(_ ssh: SSHProgram) { self.ssh = ssh }

    public func open(to host: RemoteHost) -> (any RemoteLine)? { ssh.start(.bridge, on: host) }
}
