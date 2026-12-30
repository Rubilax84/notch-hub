import RemoteHosts

/// The line under a server's name, and the one button that goes on from there. All of it is in our own words.
struct ServerFace: Equatable {
    enum Action: String { case setUp = "Set Up Again", update = "Update Helper", connect = "Connect Here", cancel = "Cancel" }

    let detail: String
    let action: Action?
    let light: ConnectionLight

    /// While Sessions is off nothing is connected or set up. What is under way can be ended all the same.
    init(_ server: Server, _ step: ServerStore.Step?, _ state: RemoteState?, isSessionsOn: Bool = true) {
        let (detail, action, light): (String, Action?, ConnectionLight) = switch step {
        case .notSetUp(let failure) where failure.isPartial:
            { ("\($0.detail) \(failure.words)", $0.action ?? .setUp, $0.light == .good ? .attention : $0.light) }(ServerFace(server, nil, state, isSessionsOn: isSessionsOn))
        case .settingUp: ("Setting up…", .cancel, .underWay)
        case .removing: ("Removing…", .cancel, .underWay)
        case .notSetUp(let failure): (failure.words, .setUp, .broken)
        case .notRemoved(let failure): (failure.words, nil, .broken)
        case nil where !server.isOn: ("Off.", nil, .off)
        case nil where !isSessionsOn: ("Off, as Sessions is.", nil, .off)
        case nil:
            switch state {
            case .connected: ("Connected.", nil, .good)
            case .outdated: ("Connected. The helper there is from an earlier Notch Hub.", .update, .attention)
            case .unreachable(let obstacle): ("\(obstacle?.words ?? "Not reached with ssh.") Notch Hub goes on trying.", nil, .broken)
            case .needsSettingUp: ("The helper is missing there, or is of another version.", .setUp, .attention)
            case .takenOver: ("Another Notch Hub has connected to it.", .connect, .attention)
            case .connecting, .off, nil: ("Connecting…", nil, .underWay)
            }
        }
        self.detail = detail
        self.light = light
        self.action = isSessionsOn || action == .cancel ? action : nil
    }
}

extension SetUpFailure {
    var words: String {
        switch self {
        case .unreachable(let obstacle): obstacle?.words ?? "ssh could not sign in, or the connection broke."
        case .broken: "The connection broke."
        case .unknownSystem: "It runs neither Linux nor macOS."
        case .unknownMachine: "There is no helper for its kind of processor."
        case .noAgent: "Neither Claude Code nor Codex was found there."
        case .folder: "The folder ~/.notch-hub cannot be used there."
        case .helper: "The helper did not arrive whole, or does not start there."
        case .plugin(let agents), .without(let agents): "\(agents.joined(separator: " and ")) did not take the change there."
        case .tooLong: "It took too long."
        case .unclear: "Its answer could not be read."
        }
    }
}

extension Obstacle {
    var words: String {
        switch self {
        case .unknownName: "This name is not found. Is it spelled right, and are you online?"
        case .noNetwork: "This Mac has no network."
        case .closed: "It is there, but takes no ssh. On a Mac turn on Remote Login."
        case .noAnswer: "It does not answer."
        case .noWay: "It is off, or macOS keeps Notch Hub out of your local network: allow that in System Settings, under Privacy & Security."
        case .unknownKey: "ssh does not know it yet. Sign in once in a terminal."
        case .changedKey: "It is not the server ssh knows by this name. Look in a terminal what ssh says."
        case .refused: "It did not let you in by a key. One with a passphrase needs ssh-add first."
        case .noPlace: "It let you in, but the folder ~/.notch-hub cannot be used there."
        }
    }
}
