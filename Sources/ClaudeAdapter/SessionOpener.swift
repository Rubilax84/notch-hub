import AppKit
import Core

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
        var current = processID
        for _ in 0..<32 {
            if let app = NSRunningApplication(processIdentifier: current), app.activationPolicy == .regular { return app }
            guard let parent = processes.parent(of: current), parent > 1 else { return nil }
            current = parent
        }
        return nil
    }
}
