import SettingsWindow
import SwiftUI

extension SettingsPane {
    static func plugins(_ plugins: Plugins) -> SettingsPane {
        SettingsPane(title: "Plugins", symbol: "puzzlepiece.extension") { PluginsPane(plugins: plugins) }
    }
}

private struct PluginsPane: View {
    let plugins: Plugins

    var body: some View {
        Form {
            Section {
                ForEach(plugins.all) { plugin in
                    SwitchRow(plugin.name, plugins.summary(of: plugin), isOn: Binding { plugins.isOn(plugin.id) } set: { plugins.turn(plugin, on: $0) }) {
                        Image(systemName: plugin.symbol)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(plugin.color.gradient, in: .rect(cornerRadius: 8, style: .continuous))
                    }
                }
            } footer: {
                Text("A plugin that is off does not run at all.").foregroundStyle(.secondary)
            }
        }
    }
}
