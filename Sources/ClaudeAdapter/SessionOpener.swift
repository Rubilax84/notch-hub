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
        guard let app = owner(of: session)?.bundleURL else { return false }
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

    /// Whether there is an app to bring to the front.
    public func hasWindow(_ session: Session) -> Bool { owner(of: session) != nil }

    func owner(of session: Session) -> NSRunningApplication? {
        // On another computer: here its process id is that of somebody else.
        guard session.id.source.computer == nil else { return nil }
        for process in processes.lineage(of: session.processID) {
            if let app = NSRunningApplication(processIdentifier: process), app.activationPolicy == .regular { return app }
        }
        return nil
    }
}
