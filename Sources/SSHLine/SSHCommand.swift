import RemoteHosts

/// What `ssh` is started with.
struct SSHCommand {
    /// The number is that of the messages: `RemoteFrame` here, `helper/src/bridge.rs` there.
    static let bridge: StaticString = "exec ~/.notch-hub/notch-remote bridge 1"

    /// Whatever the user's own settings open besides, such as forwarded ports, belongs to the terminal and not to us.
    private static let options = [
        "BatchMode=yes", "ConnectTimeout=15", "ServerAliveInterval=15", "ServerAliveCountMax=2", "ClearAllForwardings=yes",
        "ForwardAgent=no", "ForwardX11=no", "PermitLocalCommand=no", "RemoteCommand=none",
        "ControlMaster=no", // the user's own connections would end with ours. One that is open already may still be used.
    ]

    private let host: RemoteHost
    private let command: StaticString

    /// `command` goes to a shell on the server. It is written in this program: no name and no text from elsewhere can get into it.
    init(_ host: RemoteHost, _ command: StaticString) {
        self.host = host
        self.command = command
    }

    var arguments: [String] { ["-T"] + Self.options.flatMap { ["-o", $0] } + ["--", host.name, "\(command)"] }
}
