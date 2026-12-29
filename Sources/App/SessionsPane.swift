import AgentLink
import LinkFeature
import SettingsWindow
import SwiftUI

extension SettingsPane {
    /// `isRunning` tells whether the sessions are in the hub at all.
    static func sessions(_ preferences: Preferences, _ answering: Answering, _ connections: [AgentConnection], isRunning: @escaping () -> Bool) -> SettingsPane {
        SettingsPane(title: "Sessions", symbol: "sparkles") { SessionsPane(preferences: preferences, answering: answering, connections: connections, isRunning: isRunning) }
    }
}

private struct SessionsPane: View {
    @Bindable var preferences: Preferences
    let answering: Answering
    let connections: [AgentConnection]
    let isRunning: () -> Bool

    var body: some View {
        Form {
            let logins = ConnectedLogin.all(of: connections)
            if !logins.isEmpty {
                Section("Agents") { ForEach(logins) { LoginRow(login: $0.login, connection: $0.connection, preferences: preferences) } }
            }
            Section {
                SwitchRow(
                    "Answer Requests from the Notch",
                    answering.hasFailed ? "This could not start. Quit Notch Hub and open it again." : "When this is off, each agent asks by itself.",
                    isOn: Binding { answering.isOn } set: { answering.turn(on: $0) }
                )
                SwitchRow("Show Idle Sessions", "Those in which nothing happens now, with the time since.", isOn: $preferences.showsIdle)
                SwitchRow("Show Background Sessions", "Those a program has started. One that waits for you is always shown.", isOn: $preferences.showsBackground)
            } footer: {
                if !isRunning() { Text("Sessions is off in Plugins.").foregroundStyle(.secondary) }
            }
            .disabled(!isRunning())
        }
    }
}

/// A login and whose it is. Two agents may call theirs the same, and rows of one id would be drawn as one.
@MainActor
struct ConnectedLogin: Identifiable {
    struct ID: Hashable { let connection: String, login: String }

    let connection: AgentConnection
    let login: AgentLogin
    nonisolated let id: ID

    static func all(of connections: [AgentConnection]) -> [ConnectedLogin] {
        connections.flatMap { connection in
            connection.store.logins.map { ConnectedLogin(connection: connection, login: $0, id: ID(connection: connection.id, login: $0.id)) }
        }
    }
}

/// Whether the requests of one login come to the notch.
private struct LoginRow: View {
    let login: AgentLogin
    let connection: AgentConnection
    let preferences: Preferences

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            row
            if login.isOutdated, step == nil {
                Button("Update") { connection.store.turn(login, on: true) }.accessibilityLabel("Update the plugin, \(name)")
            }
        }
    }

    private var name: String { login.name.map { "\(connection.words.agent), \($0)" } ?? connection.words.agent }

    private var row: some View {
        SwitchRow(name, detail, isOn: Binding { isOn } set: { isOn in
            if isOn { preferences.offersOff.remove(connection.id) } else { preferences.offersOff.insert(connection.id) } // who takes it out does not want it offered again
            connection.store.turn(login, on: isOn)
        })
        .disabled(isWorking)
    }

    private var step: LinkStore.Step? { connection.store.steps[login.id] }

    private var isWorking: Bool { if case .working = step { true } else { false } }

    /// Under way it stands where the user has put it.
    private var isOn: Bool { if case .working(let on) = step { on } else { login.isLinked || login.isOutdated } }

    private var detail: String {
        switch step {
        case .working(let on): !on ? "Disconnecting…" : login.isOutdated ? "Updating…" : "Connecting…"
        case .failed: "\(connection.words.agent) did not take the change. Try again."
        case nil where login.isOutdated: "Connected. Its plugin is from an earlier Notch Hub."
        case nil: login.isLinked ? "Connected. \(connection.words.afterwards)." : "Not connected. It asks in its own window."
        }
    }
}
