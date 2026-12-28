import SettingsWindow
import SwiftUI

extension SettingsPane {
    /// `isRunning` tells whether the sessions are in the hub at all.
    static func sessions(_ preferences: Preferences, _ answering: Answering, isRunning: @escaping () -> Bool) -> SettingsPane {
        SettingsPane(title: "Sessions", symbol: "sparkles") { SessionsPane(preferences: preferences, answering: answering, isRunning: isRunning) }
    }
}

private struct SessionsPane: View {
    @Bindable var preferences: Preferences
    let answering: Answering
    let isRunning: () -> Bool

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding { answering.isOn } set: { answering.turn(on: $0) }) {
                    Text("Answer Requests from the Notch")
                    Text(answering.hasFailed ? "This could not start. Quit Notch Hub and open it again." : "When this is off, Claude asks by itself.")
                }
                Toggle(isOn: $preferences.showsBackground) {
                    Text("Show Background Sessions")
                    Text("Those a program has started for itself. One that waits for you is always shown.")
                }
            } footer: {
                if !isRunning() { Text("Sessions is off in Plugins.").foregroundStyle(.secondary) }
            }
            .disabled(!isRunning())
        }
    }
}
