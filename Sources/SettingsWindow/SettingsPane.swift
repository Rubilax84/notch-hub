import SwiftUI

/// One tab of the settings. The window shows what it is given and does not know what is set there.
@MainActor
public struct SettingsPane {
    public let title: String
    public let symbol: String
    let content: () -> AnyView

    public init(title: String, symbol: String, @ViewBuilder content: @escaping () -> some View) {
        self.title = title
        self.symbol = symbol
        self.content = { AnyView(content()) }
    }
}
