import NotchShell
import Observation
import ServiceManagement

/// Whether macOS opens the hub at login. macOS alone keeps the answer: the user can change it in System Settings too.
@MainActor
protocol LoginItem {
    var isEnabled: Bool { get }
    func enable() throws
    func disable() throws
    func openSettings()
}

struct MacLoginItem: LoginItem {
    var isEnabled: Bool { SMAppService.mainApp.status == .enabled }
    func enable() throws { try SMAppService.mainApp.register() }
    func disable() throws { try SMAppService.mainApp.unregister() }
    func openSettings() { SMAppService.openSystemSettingsLoginItems() }
}

/// The switch for it. Off until the user turns it on.
@MainActor @Observable
final class OpenAtLogin: MenuSwitch {
    let title = "Open at Login" // the words of the Dock and of System Settings
    private(set) var isOn = false
    @ObservationIgnored private let item: any LoginItem

    init(_ item: any LoginItem = MacLoginItem()) { self.item = item }

    func refresh() {
        let isEnabled = item.isEnabled
        if isOn != isEnabled { isOn = isEnabled }
    }

    /// What counts is what macOS says afterwards, not whether the call failed. Where it did not do as asked, such as after the user has
    /// switched the hub off in System Settings, only the user can change it, and is led there.
    func turn(on: Bool) {
        do { try on ? item.enable() : item.disable() } catch { /* told by the state below */ }
        refresh()
        if isOn != on { item.openSettings() }
    }
}
