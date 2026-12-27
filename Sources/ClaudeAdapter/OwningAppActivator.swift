import AppKit
import Core

/// Brings forward the app that a session runs in: the Claude app, a terminal or an editor.
/// Claude has no link to one open session, so this is as near as the user can be taken.
@MainActor
public struct OwningAppActivator {
    private let processes = SystemProcessInspector()

    public init() {}

    /// `false` when no app owns the session, as inside `tmux`.
    public func open(_ session: Session) -> Bool {
        guard let app = owner(of: session.processID), let url = app.bundleURL else { return false }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration)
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
