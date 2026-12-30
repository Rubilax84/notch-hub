import Foundation
import SystemWatch

/// The panes of Warp. It cannot be told to show one by events, but gives each a link to itself, in a variable that all that runs there inherits:
/// `crates/warp_terminal/src/focus_env.rs` in its source, since May 2026. Its documentation does not have it.
struct WarpPanes {
    static let variable = "WARP_FOCUS_URL"
    /// By app, what its links begin with.
    private static let schemes = ["dev.warp.Warp-Stable": "warp", "dev.warp.Warp-Preview": "warppreview"]

    let variables: any VariableFinding

    /// `nil` in any other app, though the variable may be there: an editor that was started from Warp inherits it too.
    func link(to processID: Int32, in app: String?) -> URL? {
        guard let scheme = app.flatMap({ Self.schemes[$0] }), let text = variables.variable(Self.variable, of: processID) else { return nil }
        // Whoever starts a process chooses its variables. This form can only name a pane.
        let start = scheme + "://session/"
        guard text.hasPrefix(start), text.dropFirst(start.count).wholeMatch(of: /[0-9a-f]{32}/) != nil else { return nil }
        return URL(string: text)
    }
}
