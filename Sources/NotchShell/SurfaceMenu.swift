import SwiftUI

/// Something of the whole app that is on or off, in the menu of the hub. The shell shows it and does not know what it does.
@MainActor
public protocol MenuSwitch: AnyObject, Observable {
    var title: String { get }
    var isOn: Bool { get }
    func turn(on: Bool)
    /// The menu can be reached from now on: what is true may have been changed elsewhere.
    func refresh()
}

/// What stands behind "…" and behind a right click.
struct SurfaceMenu: View {
    let switches: [any MenuSwitch]

    var body: some View {
        ForEach(switches, id: \.title) { item in
            Toggle(item.title, isOn: Binding { item.isOn } set: { item.turn(on: $0) })
        }
        if !switches.isEmpty { Divider() }
        Button("Quit Notch Hub") { NSApplication.shared.terminate(nil) }
    }
}
