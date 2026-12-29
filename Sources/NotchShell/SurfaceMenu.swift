import SwiftUI

/// A line in the menu of the hub. The shell shows it and does not know what it does.
@MainActor
public struct MenuCommand {
    let title: String
    /// What it does is seen in the hub itself. Otherwise the hub closes first, for what a command opens is not to stand behind it.
    let staysOpen: Bool
    /// Whether it is of use now. Asked again whenever something it has read changes.
    let isThere: () -> Bool
    let action: () -> Void

    public init(_ title: String, staysOpen: Bool = false, isThere: @escaping () -> Bool = { true }, action: @escaping () -> Void) {
        self.title = title
        self.staysOpen = staysOpen
        self.isThere = isThere
        self.action = action
    }
}

/// What stands behind "…" and behind a right click.
struct SurfaceMenu: View {
    let commands: [MenuCommand]

    var body: some View {
        let there = commands.filter { $0.isThere() }
        ForEach(there, id: \.title) { Button($0.title, action: $0.action) }
        if !there.isEmpty { Divider() }
        Button("Quit Notch Hub") { NSApplication.shared.terminate(nil) }
    }
}
