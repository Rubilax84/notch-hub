import RemoteHosts

/// What `ssh` is started with.
struct SSHCommand {
    /// Whatever the user's own settings open besides, such as forwarded ports, belongs to the terminal and not to us.
    private static let options = [
        "BatchMode=yes", "ConnectTimeout=15", "ServerAliveInterval=15", "ServerAliveCountMax=2", "ClearAllForwardings=yes",
        "ForwardAgent=no", "GSSAPIDelegateCredentials=no", "ForwardX11=no", "PermitLocalCommand=no", "RemoteCommand=none",
        // Settings for a tunnel, under which nothing would be run there, or it would hear nothing from us.
        "SessionType=default", "StdinNull=no", "ForkAfterAuthentication=no",
        "UpdateHostKeys=no", // the list of known servers is the user's
        "LogLevel=INFO", // `Obstacle` reads what it says
        "ControlMaster=no", // the user's own connections would end with ours. One that is open already may still be used.
    ]

    private let host: RemoteHost
    private let command: RemoteCommand
    private let isAlone: Bool

    /// `isAlone` when it has to make a connection of its own, also where the user has one open.
    init(_ host: RemoteHost, _ command: RemoteCommand, isAlone: Bool = false) {
        self.host = host
        self.command = command
        self.isAlone = isAlone
    }

    var arguments: [String] { ["-T"] + (Self.options + (isAlone ? ["ControlPath=none"] : [])).flatMap { ["-o", $0] } + ["--", host.name, command.text] }
}
