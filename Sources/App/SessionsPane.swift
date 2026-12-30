import AgentLink
import LinkFeature
import SettingsWindow
import SwiftUI

extension SettingsPane {
    /// `running` has the sessions of now, `tabs` the terminals in which no tab can be chosen, and `isRunning` tells whether they are in the hub at all.
    static func sessions(_ preferences: Preferences, _ answering: Answering, _ connections: [AgentConnection], _ running: RunningSessions, _ tabs: TabAccess, isRunning: @escaping () -> Bool) -> SettingsPane {
        SettingsPane(title: "Sessions", symbol: "sparkles") { SessionsPane(preferences: preferences, answering: answering, connections: connections, running: running, tabs: tabs, isRunning: isRunning) }
    }
}

private struct SessionsPane: View {
    @Bindable var preferences: Preferences
    let answering: Answering
    let connections: [AgentConnection]
    let running: RunningSessions
    let tabs: TabAccess
    let isRunning: () -> Bool

    var body: some View {
        Form {
            Section("Agents") {
                ForEach(ConnectedLogin.all(of: connections)) { LoginRow(login: $0.login, connection: $0.connection, preferences: preferences, running: running, hindrance: hindrance) }
                ForEach(AbsenceLines.all(of: connections), id: \.self) { Text($0).foregroundStyle(.secondary) }
            }
            Section {
                SwitchRow(
                    "Answer Requests from the Notch",
                    answering.hasFailed ? "This could not start. Quit Notch Hub and open it again." : "When this is off, each agent asks by itself.",
                    isOn: Binding { answering.isOn } set: { answering.turn(on: $0) }
                )
                Picker(selection: $preferences.afterPlan) {
                    ForEach(AfterPlan.allCases, id: \.self) { Text($0.name) }
                } label: {
                    Text("After You Approve a Plan")
                    Text(preferences.afterPlan.detail)
                }
                .disabled(!answering.isOn)
                SwitchRow("Show Idle Sessions", "Those in which nothing happens now, with the time since.", isOn: $preferences.showsIdle)
                SwitchRow("Show Background Sessions", "Those a program has started. One that waits for you is always shown.", isOn: $preferences.showsBackground)
            } footer: {
                if !isRunning() { Text("Sessions is off in Plugins.").foregroundStyle(.secondary) }
            }
            .disabled(!isRunning())
            if isRunning(), !tabs.refused.isEmpty { Section { ForEach(tabs.refused, id: \.self) { TabsRefused(terminal: $0) } } }
        }
    }

    private var hindrance: LoginFace.Hindrance? { !isRunning() ? .sessionsOff : !answering.isOn ? .answeringOff : answering.hasFailed ? .answeringFailed : nil }
}

/// Says why a click on a session there brings only the app to the front, and leads to where that is changed.
private struct TabsRefused: View {
    let terminal: String

    var body: some View {
        LabeledContent {
            Button("System Settings…") { NSWorkspace.shared.open(Self.automation) }
        } label: {
            Text("A click cannot choose the tab in \(terminal).").foregroundStyle(.secondary)
        }
    }

    /// Privacy & Security, Automation.
    private static let automation = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Automation")!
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
    let running: RunningSessions
    let hindrance: LoginFace.Hindrance?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SwitchRow(name, face.detail, light: face.light, isOn: Binding { face.isOn } set: { isOn in
                if isOn { preferences.offersOff.remove(connection.id) } else { preferences.offersOff.insert(connection.id) } // who takes it out does not want it offered again
                connection.store.turn(login, on: isOn)
            })
            .disabled(step?.isUnderWay == true)
            if login.isOutdated, step == nil {
                Button("Update") { connection.store.turn(login, on: true) }.accessibilityLabel("Update the connection, \(name)")
            }
        }
    }

    private var name: String { login.name.map { "\(connection.words.offer.agent), \($0)" } ?? connection.words.offer.agent }
    private var step: LinkStore.Step? { connection.store.steps[login.id] }
    private var face: LoginFace { LoginFace(login, step, connection.words, isLately: connection.store.linkedLately.contains(login.id), isRunning: running.isRunning(connection.words.offer.agent), hindrance) }
}
