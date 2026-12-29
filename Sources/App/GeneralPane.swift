import AppKit
import NotchShell
import SettingsWindow
import SwiftUI
import UpdateFeature

extension SettingsPane {
    /// `version` as the bundle has it: a program outside of one has none.
    static func general(_ login: OpenAtLogin, _ preferences: Preferences, _ updates: UpdateStore?, version: String? = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) -> SettingsPane {
        SettingsPane(title: "General", symbol: "gearshape") { GeneralPane(login: login, preferences: preferences, updates: updates, version: version) }
    }
}

private struct GeneralPane: View {
    let login: OpenAtLogin
    @Bindable var preferences: Preferences
    let updates: UpdateStore?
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
                        Text("Always").tag(CapsuleRule.always)
                    }
                }
                if let updates { UpdateSection(updates: updates) }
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

private struct UpdateSection: View {
    @Bindable var updates: UpdateStore

    var body: some View {
        Section {
            Toggle(isOn: $updates.looksByItself) {
                Text("Look for New Versions")
                Text("Once a day. Nothing is installed before you agree.")
            }
            LabeledContent(updates.waiting.map { "Version \($0) is ready" } ?? "New Version") {
                Button(updates.waiting == nil ? "Check Now" : "Look") { updates.check() }
            }
        }
    }
}
