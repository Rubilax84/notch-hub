import AgentLink
import LinkFeature
import SettingsWindow
import SwiftUI

extension SettingsPane {
    /// `isRunning` tells whether the sessions are in the hub at all.
    static func sessions(_ preferences: Preferences, _ answering: Answering, _ claude: LinkStore, isRunning: @escaping () -> Bool) -> SettingsPane {
        SettingsPane(title: "Sessions", symbol: "sparkles") { SessionsPane(preferences: preferences, answering: answering, claude: claude, isRunning: isRunning) }
    }
}

private struct SessionsPane: View {
    @Bindable var preferences: Preferences
    let answering: Answering
    let claude: LinkStore
    let isRunning: () -> Bool

    var body: some View {
        Form {
            if !claude.logins.isEmpty {
                Section { ForEach(claude.logins) { ClaudeRow(login: $0, claude: claude, preferences: preferences) } }
            }
            Section {
                SwitchRow(
                    "Answer Requests from the Notch",
                    answering.hasFailed ? "This could not start. Quit Notch Hub and open it again." : "When this is off, Claude asks by itself.",
                    isOn: Binding { answering.isOn } set: { answering.turn(on: $0) }
                )
                SwitchRow("Show Background Sessions", "Those a program has started. One that waits for you is always shown.", isOn: $preferences.showsBackground)
            } footer: {
                if !isRunning() { Text("Sessions is off in Plugins.").foregroundStyle(.secondary) }
            }
            .disabled(!isRunning())
        }
    }
}

/// Whether the requests of one login come to the notch.
private struct ClaudeRow: View {
    let login: AgentLogin
    let claude: LinkStore
    let preferences: Preferences

    var body: some View {
        SwitchRow(login.name.map { "Connect Claude, \($0)" } ?? "Connect Claude", detail, isOn: Binding { isOn } set: { isOn in
            if !isOn { preferences.offersClaude = false } // who takes it out does not want it offered again
            claude.turn(login, on: isOn)
        })
        .disabled(claude.steps[login.id] == .working)
    }

    /// Under way it stands where the user has put it.
    private var isOn: Bool { claude.steps[login.id] == .working ? !login.isLinked : login.isLinked }

    private var detail: String {
        switch claude.steps[login.id] {
        case .working: login.isLinked ? "Disconnecting…" : "Connecting…"
        case .failed: "Claude did not take the change. Try again."
        case nil: "Its requests come to the notch, in sessions started afterwards."
        }
    }
}
