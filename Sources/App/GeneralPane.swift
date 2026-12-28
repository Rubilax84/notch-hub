import AppKit
import NotchShell
import SettingsWindow
import SwiftUI

extension SettingsPane {
    /// `version` as the bundle has it: a program outside of one has none.
    static func general(_ login: OpenAtLogin, _ preferences: Preferences, version: String? = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) -> SettingsPane {
        SettingsPane(title: "General", symbol: "gearshape") { GeneralPane(login: login, preferences: preferences, version: version) }
    }
}

private struct GeneralPane: View {
    let login: OpenAtLogin
    @Bindable var preferences: Preferences
    let version: String?

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    Toggle("Open at Login", isOn: Binding { login.isOn } set: { login.turn(on: $0) })
                }
                Section {
                    Picker("On Displays without a Notch", selection: $preferences.capsule) {
                        Text("While Something Goes On").tag(CapsuleRule.whenBusy)
                        Text("Only When You Are Needed").tag(CapsuleRule.whenNeeded)
                    }
                }
            }
            HStack {
                if let version { Text("Version \(version)").foregroundStyle(.secondary).textSelection(.enabled) }
                Spacer()
                // Where neither the notch nor a capsule is seen, this is the only way out.
                Button("Quit Notch Hub") { NSApplication.shared.terminate(nil) }
            }
            .padding([.horizontal, .bottom], 20) // from edge to edge of the groups above
        }
    }
}
