import RemoteHosts

/// The line under a server's name, and the one button that goes on from there. All of it is in our own words.
struct ServerFace: Equatable {
    enum Action: String { case setUp = "Set Up Again", update = "Update Helper", connect = "Connect Here", cancel = "Cancel" }

    let detail: String
    let action: Action?

    init(_ server: Server, _ step: ServerStore.Step?, _ state: RemoteState?) {
        (detail, action) = switch step {
        case .notSetUp(let failure) where failure.isPartial:
            { ("\($0.detail) \(failure.words)", $0.action ?? .setUp) }(ServerFace(server, nil, state))
        case .settingUp: ("Setting up…", .cancel)
        case .removing: ("Removing…", .cancel)
        case .notSetUp(let failure): (failure.words, .setUp)
        case .notRemoved(let failure): (failure.words, nil)
        case nil where !server.isOn: ("Off.", nil)
        case nil:
            switch state {
            case .connected: ("Connected.", nil)
            case .outdated: ("Connected. The helper there is from an earlier Notch Hub.", .update)
            case .unreachable(let obstacle): ("\(obstacle?.words ?? "Not reached with ssh.") Notch Hub goes on trying.", nil)
            case .needsSettingUp: ("The helper is missing there, or is of another version.", .setUp)
            case .takenOver: ("Another Notch Hub has connected to it.", .connect)
            case .connecting, .off, nil: ("Connecting…", nil)
            }
        }
    }
}

extension SetUpFailure {
    var words: String {
        switch self {
        case .unreachable(let obstacle): obstacle?.words ?? "ssh could not sign in, or the connection broke."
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
        case .unknownName: "There is no computer with this name."
        case .noAnswer: "It does not answer."
        case .noWay: "It is off, or macOS keeps Notch Hub out of your local network: allow that in System Settings, under Privacy & Security."
        case .unknownKey: "ssh does not know it yet. Sign in once in a terminal."
        case .changedKey: "It is not the server ssh knows by this name. Look in a terminal what ssh says."
        case .refused: "It did not let you in. It has to take a key, without asking for a password."
        }
    }
}
