import SwiftUI

/// A line in the menu of the hub. The shell shows it and does not know what it does.
@MainActor
public struct MenuCommand {
    let title: String
    let action: () -> Void

    public init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }
}

/// What stands behind "…" and behind a right click.
struct SurfaceMenu: View {
    let commands: [MenuCommand]

    var body: some View {
        ForEach(commands, id: \.title) { Button($0.title, action: $0.action) }
        if !commands.isEmpty { Divider() }
        Button("Quit Notch Hub") { NSApplication.shared.terminate(nil) }
    }
}
