import AppKit

/// The copy of the app that was there first.
@MainActor
enum OtherCopy {
    /// Has macOS open it once more, at which it shows its settings, as an earlier version does too. Where no such app is found nothing happens.
    static func open() async {
        guard let id = Bundle.main.bundleIdentifier,
              let place = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { $0 != .current })?.bundleURL else { return }
        _ = try? await NSWorkspace.shared.openApplication(at: place, configuration: NSWorkspace.OpenConfiguration())
    }
}
