import AppKit
import NotchShell
import SettingsWindow
import SwiftUI
import UpdateFeature

extension SettingsPane {
    /// `version` as the bundle has it: a program outside of one has none.
    static func general(_ login: OpenAtLogin, _ preferences: Preferences, _ updates: UpdateStore?, hasNotch: @escaping @MainActor () -> Bool = { Displays.haveNotch() }, version: String? = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) -> SettingsPane {
        SettingsPane(title: "General", symbol: "gearshape") { GeneralPane(login: login, preferences: preferences, updates: updates, findNotch: hasNotch, version: version) }
    }
}

private struct GeneralPane: View {
    let login: OpenAtLogin
    @Bindable var preferences: Preferences
    let updates: UpdateStore?
    let findNotch: @MainActor () -> Bool
    let version: String?
    @State private var hasNotch: Bool

    init(login: OpenAtLogin, preferences: Preferences, updates: UpdateStore?, findNotch: @escaping @MainActor () -> Bool, version: String?) {
        (self.login, self.preferences, self.updates, self.findNotch, self.version) = (login, preferences, updates, findNotch, version)
        _hasNotch = State(initialValue: findNotch())
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(WayIn.words(hasNotch: hasNotch, preferences.capsule))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding([.horizontal, .top], 20) // from edge to edge of the groups below
                .onReceive(NotificationCenter.default.publisher(for: Displays.change)) { _ in hasNotch = findNotch() }
            Form {
                Section {
                    Toggle(isOn: Binding { login.isOn } set: { login.turn(on: $0) }) {
                        Text("Open at Login")
                        if !login.canTurn { Text("Move Notch Hub to Applications first.") }
                    }
                    .disabled(!login.canTurn)
                }
                Section {
                    Picker("On Displays without a Notch", selection: $preferences.capsule) {
                        Text("While Something Goes On").tag(CapsuleRule.whenBusy)
                        Text("Only When You Are Needed").tag(CapsuleRule.whenNeeded)
                        Text("Always").tag(CapsuleRule.always)
                        Text("Never").tag(CapsuleRule.never)
                    }
                }
                Section {
                    Toggle(isOn: $preferences.lightsUp) {
                        Text("Light Up When Something Happens")
                        Text("A glow stays while something waits for you or has failed.")
                    }
                    Toggle(isOn: $preferences.glowsForLoad) {
                        Text("Glow While the Mac Works Hard")
                        Text("Yellow after 20 seconds at 70% or with little memory left, red at its limit.")
                    }
                    .disabled(!preferences.lightsUp)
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
