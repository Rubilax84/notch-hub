import RemoteHosts

/// What `ssh` is started with.
struct SSHCommand {
    /// Whatever the user's own settings open besides, such as forwarded ports, belongs to the terminal and not to us.
    private static let options = [
        "BatchMode=yes", "ConnectTimeout=15", "ServerAliveInterval=15", "ServerAliveCountMax=2", "ClearAllForwardings=yes",
        "ForwardAgent=no", "ForwardX11=no", "PermitLocalCommand=no", "RemoteCommand=none",
        "ControlMaster=no", // the user's own connections would end with ours. One that is open already may still be used.
    ]

    private let host: RemoteHost
    private let command: RemoteCommand

    init(_ host: RemoteHost, _ command: RemoteCommand) {
        self.host = host
        self.command = command
    }

    var arguments: [String] { ["-T"] + Self.options.flatMap { ["-o", $0] } + ["--", host.name, command.text] }
}
