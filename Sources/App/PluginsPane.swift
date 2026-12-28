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
                    Toggle(isOn: Binding { plugins.isOn(plugin.id) } set: { plugins.turn(plugin, on: $0) }) {
                        Label {
                            Text(plugin.name)
                            Text(plugin.summary)
                        } icon: {
                            Image(systemName: plugin.symbol)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(.white)
                                .frame(width: 28, height: 28)
                                .background(plugin.color.gradient, in: .rect(cornerRadius: 7, style: .continuous))
                        }
                    }
                }
            } footer: {
                Text("A plugin that is off does not run at all.").foregroundStyle(.secondary)
            }
        }
    }
}
