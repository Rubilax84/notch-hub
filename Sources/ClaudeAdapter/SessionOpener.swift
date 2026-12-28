import AppKit
import Core
import SystemWatch

/// Takes the user to a session: to the session itself where its app has a link for that,
/// otherwise to the app it runs in, such as a terminal or an editor.
@MainActor
public struct SessionOpener {
    private let processes = SystemProcessInspector()

    public init() {}

    /// `false` when no app owns the session, as inside `tmux`.
    public func open(_ session: Session) -> Bool {
        guard let app = owner(of: session.processID)?.bundleURL else { return false }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        if let link = session.link {
            // Handed to the owner by name: another app could have claimed the scheme.
            NSWorkspace.shared.open([link], withApplicationAt: app, configuration: configuration)
        } else {
            NSWorkspace.shared.openApplication(at: app, configuration: configuration)
        }
        return true
    }

    func owner(of processID: Int32) -> NSRunningApplication? {
        for process in processes.lineage(of: processID) {
            if let app = NSRunningApplication(processIdentifier: process), app.activationPolicy == .regular { return app }
        }
        return nil
    }
}
