import Dispatch
import OSLog
import SystemWatch

/// The running app that a session belongs to, as far as it matters for its tabs.
@MainActor
struct OwnerApp {
    let id: String?
    let processID: Int32
    let bringToFront: @MainActor () -> Void
}

/// What a click on a session in a terminal does: its tab where that can be had in time, and the app in front in any case.
@MainActor
final class TabChooser {
    static let limit = Duration.seconds(2)

    private let terminals: [any TerminalTabs]
    private let processes: any TerminalFinding
    private let limit: Duration
    private(set) var isUnderWay = false
    /// The click under way has brought its app to the front already.
    private var hasCome = false
    private let log = Logger(subsystem: "com.rubilax84.notchhub", category: "tabs")

    init(_ terminals: [any TerminalTabs], _ processes: any TerminalFinding, limit: Duration = TabChooser.limit) {
        (self.terminals, self.processes, self.limit) = (terminals, processes, limit)
    }

    /// While one click is under way another starts nothing new. It may stand in the question of macOS for long: then the app comes as ever.
    func show(_ process: Int32, in app: OwnerApp) {
        guard !isUnderWay else {
            if hasCome { app.bringToFront() }
            return
        }
        guard let tabs = terminals.first(where: { $0.app == app.id }), let terminal = processes.terminal(of: process) else { return app.bringToFront() }
        (isUnderWay, hasCome) = (true, false)
        Task {
            if await !choose(terminal, tabs, app) {
                let answer = await Blocking.run { tabs.consent(of: app.processID, asks: true) }
                log.notice("asked the user: \("\(answer)", privacy: .public)")
                // The answer may have taken long: the session may be over, and its number that of another process. After a no nothing is searched.
                if processes.terminal(of: process) == terminal { _ = await choose(terminal, tabs, app) }
            }
            isUnderWay = false
        }
    }

    /// `false` when the user has to be asked first.
    private func choose(_ terminal: ProcessTerminal, _ tabs: any TerminalTabs, _ app: OwnerApp) async -> Bool {
        let start = ContinuousClock.now, end = start + limit
        let late = Task {
            try await Task.sleep(until: end)
            if !hasCome { come(app) }
        }
        let (consent, found) = await Blocking.run {
            let consent = tabs.consent(of: app.processID, asks: false)
            return (consent, consent == .given ? tabs.choose(terminal.path, in: app.processID, until: end) : nil)
        }
        late.cancel()
        if found == .chosen || !hasCome { come(app) }
        let outcome = found.map { "tab \($0)" } ?? "consent \(consent)", took = Int((.now - start) / .milliseconds(1))
        log.notice("\(outcome, privacy: .public), \(took) ms")
        return consent != .undecided
    }

    private func come(_ app: OwnerApp) {
        hasCome = true
        app.bringToFront()
    }
}

/// Calls that may stand for long, away from the main thread and from those that all tasks share.
public enum Blocking {
    public static func run<Value: Sendable>(_ work: @escaping @Sendable () -> Value) async -> Value {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async { continuation.resume(returning: work()) }
        }
    }
}
