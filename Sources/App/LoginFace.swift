import AgentLink
import LinkFeature

/// The row of a login in the settings: the line under its name, and where its switch stands.
struct LoginFace: Equatable {
    /// Why nothing comes from a login that is connected.
    enum Hindrance: CaseIterable { case sessionsOff, answeringOff, answeringFailed }

    let detail: String
    let isOn: Bool
    let light: ConnectionLight

    /// `isLately`: connected since the app was started, so that what is to be done once may still have to be done.
    /// `isRunning`: whether the agent has a session now, `nil` where nobody can tell.
    init(_ login: AgentLogin, _ step: LinkStore.Step?, _ words: ConnectionWords, isLately: Bool, isRunning: Bool? = nil, _ hindrance: Hindrance?) {
        switch step {
        case .working(let on):
            detail = !on ? "Disconnecting…" : login.isOutdated ? "Updating…" : "Connecting…"
            isOn = on // where the user has put it
            light = .underWay
            return
        case .failed: detail = "\(words.offer.agent) did not take the change. Try again."
        case nil where login.isOutdated: detail = "Its connection is from an earlier Notch Hub."
        case nil where !login.isLinked: detail = "Not connected. It asks in its own window."
        case nil:
            detail = if let hindrance { "Connected, but \(hindrance.words)." }
                else if isLately { "Connected. \(words.offer.afterwards)." }
                else if isRunning == false { "Connected. No session is running." }
                else if let hint = words.ifNothingComes { "Connected. If nothing comes, \(hint)." }
                else { "Connected." }
        }
        isOn = login.isLinked || login.isOutdated
        light = if step != nil { .broken } else if login.isOutdated { .attention } else if !login.isLinked { .off } else if hindrance != nil || isLately && words.ifNothingComes != nil { .attention } else { .good } // it may have to be trusted first
    }
}

private extension LoginFace.Hindrance {
    var words: String {
        switch self {
        case .sessionsOff: "Sessions is off"
        case .answeringOff: "answering is off"
        case .answeringFailed: "answering could not start"
        }
    }
}

/// What stands under "Agents" for those without a login: a person who does not find theirs has to learn why.
enum AbsenceLines {
    /// No connections: the app stands where it does not stay.
    ///
    /// One that is there and does not tell always has its line. Those that are not there, or not used, only where there is nobody else:
    /// not everybody has all of them.
    @MainActor
    static func all(of connections: [AgentConnection]) -> [String] {
        guard !connections.isEmpty else { return ["Move Notch Hub to Applications to connect agents."] }
        let isAnybodyThere = connections.contains { !$0.store.logins.isEmpty || $0.store.absence == .silent }
        let lines = connections.compactMap { connection -> String? in
            guard let absence = connection.store.absence, absence == .silent || !isAnybodyThere else { return nil }
            return absence.words(connection.words.program)
        }
        return lines.isEmpty && !isAnybodyThere ? ["Looking for agents…"] : lines
    }
}

private extension AgentAbsence {
    func words(_ program: String) -> String {
        switch self {
        case .missing: "\(program) was not found on this Mac."
        case .unused: "\(program) was not used on this Mac yet."
        case .silent: "\(program) did not answer."
        case .unsupported: "This copy of Notch Hub cannot connect \(program)."
        }
    }
}
