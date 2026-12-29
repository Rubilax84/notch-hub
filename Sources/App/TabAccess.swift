import AppKit
import Observation
import SessionOpening

/// Which terminals the user, or macOS, does not let the hub control: there a click brings only the app to the front.
@MainActor @Observable
final class TabAccess {
    private(set) var refused: [String] = []
    @ObservationIgnored private let terminals: [any TerminalTabs]
    @ObservationIgnored private let running: (String) -> Int32?

    init(_ terminals: [any TerminalTabs], running: @escaping (String) -> Int32? = { NSRunningApplication.runningApplications(withBundleIdentifier: $0).first?.processIdentifier }) {
        (self.terminals, self.running) = (terminals, running)
    }

    /// Asks macOS and never the user. Of an app that does not run macOS says nothing, and what was known of it stays.
    func look() async {
        for tabs in terminals {
            guard let app = running(tabs.app) else { continue }
            let consent = await Blocking.run { tabs.consent(of: app, asks: false) }
            guard consent != .unknown, refused.contains(tabs.name) != (consent == .refused) else { continue }
            if consent == .refused { refused.append(tabs.name) } else { refused.removeAll { $0 == tabs.name } }
        }
    }
}
