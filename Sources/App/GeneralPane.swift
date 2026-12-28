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
        VStack(spacing: 0) {
            Form {
                Section {
                    Toggle("Open at Login", isOn: Binding { login.isOn } set: { login.turn(on: $0) })
                }
                if let version {
                    Section { LabeledContent("Version", value: version) }
                }
            }
            // Where neither the notch nor a capsule is seen, this is the only way out. It ends where the groups above end.
            Button("Quit Notch Hub") { NSApplication.shared.terminate(nil) }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding([.horizontal, .bottom], 20)
        }
    }
}
