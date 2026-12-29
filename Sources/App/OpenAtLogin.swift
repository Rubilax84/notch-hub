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
final class OpenAtLogin {
    private(set) var isOn = false
    /// It can always be turned off. macOS remembers the place of the app, so it is turned on only where the app stays.
    var canTurn: Bool { isOn || stays }
    private let stays: Bool
    @ObservationIgnored private let item: any LoginItem

    /// `stays`: whether the app is not in a place that goes away, such as a disk image.
    init(_ item: any LoginItem = MacLoginItem(), stays: Bool = Shelf().stays) { (self.item, self.stays) = (item, stays) }

    func refresh() {
        let isEnabled = item.isEnabled
        if isOn != isEnabled { isOn = isEnabled }
    }

    /// What counts is what macOS says afterwards, not whether the call failed. Where it did not do as asked, such as after the user has
    /// switched the hub off in System Settings, only the user can change it, and is led there.
    func turn(on: Bool) {
        guard canTurn else { return }
        do { try on ? item.enable() : item.disable() } catch { /* told by the state below */ }
        refresh()
        if isOn != on { item.openSettings() }
    }
}
