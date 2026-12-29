import CoreServices
import Foundation

/// The tabs of iTerm2. It is asked which terminal each of its sessions has, and told to show one: never what is in a tab, how it is called or
/// what runs there, and nothing is ever typed.
public struct ITermTabs: TerminalTabs {
    public let app = "com.googlecode.iterm2"
    public let name = "iTerm"
    private let events: any AppleEvents

    public init() { self.init(MacAppleEvents()) }
    init(_ events: any AppleEvents) { self.events = events }

    public func consent(of processID: Int32, asks: Bool) -> Consent { events.consent(of: processID, asks: asks) }

    public func choose(_ terminal: String, in processID: Int32, until end: ContinuousClock.Instant) -> TabSearch {
        let line = EventLine(events: events, processID: processID, end: end)
        do throws(EventFailure) {
            // Each is named with its tab and window, and by an id: the order of the windows may change meanwhile.
            let sessions = try line.get(.every(Code.session, of: .every(Code.tab, of: .every(Code.window)))).leaves.compactMap(ScriptObject.init)
            var found: [ScriptObject] = []
            for session in sessions where try terminalPath(of: session, line) == terminal { found.append(session) }
            guard let session = found.first else { return .notThere }
            guard found.count == 1 else { return .ambiguous }
            guard let tab = session.owner, let window = tab.owner, tab.kind == Code.tab, window.kind == Code.window else { return .notThere }
            if try line.get(window.property(Code.isMinimised)).booleanValue { try line.set(window.property(Code.isMinimised), false) }
            for each in [tab, session, window] { try line.tell(each, Code.suite, Code.select) }
            return .chosen
        } catch {
            return error == .late ? .late : .failed(error.number)
        }
    }

    /// `nil` for a session that has ended since, or has no terminal.
    private func terminalPath(of session: ScriptObject, _ line: EventLine) throws(EventFailure) -> String? {
        do throws(EventFailure) { return try line.get(session.property(Code.terminal)).stringValue } catch {
            guard case .refusedByApp = error else { throw error }
            return nil
        }
    }

    /// From `iTerm2.sdef` in the app.
    private enum Code {
        static let window = "cwin".code, tab = "Trmt".code, session = "Trms".code
        static let terminal = "Stty".code, isMinimised = "pmnd".code
        static let suite = "Itrm".code, select = "slct".code
    }
}
