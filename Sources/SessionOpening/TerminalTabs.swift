/// Whether macOS lets the hub control another app.
public enum Consent: Equatable, Sendable {
    case given, refused
    /// The user was never asked.
    case undecided
    /// macOS did not say, as while that app does not run.
    case unknown
}

/// What came of looking for a tab. Nothing of what is in the tabs: these words go into the log.
public enum TabSearch: Equatable, Sendable {
    case chosen, notThere, ambiguous, late
    /// By the number that macOS gives for the error.
    case failed(Int)
}

/// Chooses the tab of a session in one app for terminals. Every call may take its time, so none belongs on the main thread.
public protocol TerminalTabs: Sendable {
    /// Its bundle id. By this it is chosen for a session.
    var app: String { get }
    /// What people call it.
    var name: String { get }
    /// macOS asks the user only when told to with `asks`, and the call is over when they have answered.
    func consent(of processID: Int32, asks: Bool) -> Consent
    /// Shows the one tab that has this terminal, or changes nothing. `processID` is that of the running app: it is never started.
    func choose(_ terminal: String, in processID: Int32, until end: ContinuousClock.Instant) -> TabSearch
}
