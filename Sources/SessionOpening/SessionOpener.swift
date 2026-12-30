import AppKit
import Core
import SystemWatch

/// Takes the user to a session: to the session itself, or the pane it runs in, where its app has a link for that, to its tab in a terminal that can be told to show it,
/// otherwise to the app it runs in, such as another terminal or an editor.
@MainActor
public struct SessionOpener {
    private let processes = SystemProcessInspector()
    private let tabs: TabChooser

    public init(_ terminals: [any TerminalTabs] = []) { tabs = TabChooser(terminals, processes) }

    /// `false` when no app owns the session, as inside `tmux`. One that another of `sessions` has started is seen in that one.
    public func open(_ session: Session, among sessions: [Session] = []) -> Bool {
        let session = SessionHost { Array(processes.lineage(of: $0)) }.host(of: session, among: sessions)
        guard let app = owner(of: session) else { return false }
        if let link = Self.link(to: session, in: app.bundleIdentifier, processes) {
            show(app) { NSWorkspace.shared.open([link], withApplicationAt: $0, configuration: $1) } // to the owner by name: another app could have claimed the scheme
        } else {
            tabs.show(session.processID, in: OwnerApp(id: app.bundleIdentifier, processID: app.processIdentifier) {
                show(app) { NSWorkspace.shared.openApplication(at: $0, configuration: $1) }
            })
        }
        return true
    }

    static func link(to session: Session, in app: String?, _ variables: any VariableFinding) -> URL? {
        session.link ?? WarpPanes(variables: variables).link(to: session.processID, in: app)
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

/// Never starts it: it may have been quit since it was found.
@MainActor
private func show(_ app: NSRunningApplication, by open: (URL, NSWorkspace.OpenConfiguration) -> Void) {
    guard !app.isTerminated, let place = app.bundleURL else { return }
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = true
    open(place, configuration)
}
