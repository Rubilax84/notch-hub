import AppKit
import SettingsWindow
import SwiftUI

extension SettingsPane {
    static func general(_ login: OpenAtLogin) -> SettingsPane {
        SettingsPane(title: "General", symbol: "gearshape") { GeneralPane(login: login) }
    }
}

private struct GeneralPane: View {
    let login: OpenAtLogin
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String

    var body: some View {
        Form {
            Section {
                Toggle("Open at Login", isOn: Binding { login.isOn } set: { login.turn(on: $0) })
            }
            Section {
                if let version { LabeledContent("Version", value: version) }
            } footer: {
                // Where neither the notch nor a capsule is seen, this is the only way out.
                HStack {
                    Spacer()
                    Button("Quit Notch Hub") { NSApplication.shared.terminate(nil) }
                }
            }
        }
    }
}
