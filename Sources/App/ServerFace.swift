import RemoteHosts

/// The line under a server's name, and the one button that goes on from there. All of it is in our own words.
struct ServerFace: Equatable {
    enum Action: String { case setUp = "Set Up Again", connect = "Connect Here", cancel = "Cancel" }

    let detail: String
    let action: Action?

    init(_ server: Server, _ step: ServerStore.Step?, _ state: RemoteState?) {
        (detail, action) = switch step {
        case .settingUp: ("Setting up…", .cancel)
        case .removing: ("Removing…", .cancel)
        case .notSetUp(let failure): (failure.words, .setUp)
        case .notRemoved(let failure): (failure.words, nil)
        case nil where !server.isOn: ("Off.", nil)
        case nil:
            switch state {
            case .connected: ("Connected.", nil)
            case .unreachable: ("Not reached with ssh. Notch Hub goes on trying.", nil)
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
        case .unreachable: "ssh could not sign in, or the connection broke."
        case .unknownSystem: "It runs neither Linux nor macOS."
        case .unknownMachine: "There is no helper for its kind of processor."
        case .noAgent: "Claude Code was not found there."
        case .folder: "The folder ~/.notch-hub cannot be used there."
        case .helper: "The helper did not arrive whole, or does not start there."
        case .plugin: "Claude Code did not take the change there."
        case .tooLong: "It took too long."
        case .unclear: "Its answer could not be read."
        }
    }
}
