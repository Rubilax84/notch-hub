import SettingsWindow
import SwiftUI

extension SettingsPane {
    static func programs(_ clients: KnownClients, isRunning: @escaping () -> Bool) -> SettingsPane {
        SettingsPane(title: "Programs", symbol: "square.stack.3d.up") { ProgramsPane(clients: clients, isRunning: isRunning) }
    }
}

private struct ProgramsPane: View {
    let clients: KnownClients
    let isRunning: () -> Bool

    var body: some View {
        Form {
            Section {
                if clients.all.isEmpty { Text("No program has asked to show anything yet.").foregroundStyle(.secondary) }
                ForEach(clients.all) { known in
                    SwitchRow(
                        known.name, known.isVerified ? "Known by its signature." : "Not verified: any program can use this name.",
                        isOn: Binding { known.isAllowed } set: { clients.turn(known, on: $0) }
                    )
                }
            } footer: {
                Text(isRunning() ? "Programs that may show what they do in the notch." : "Programs is off in Plugins.").foregroundStyle(.secondary)
            }
            .disabled(!isRunning())
        }
    }
}
