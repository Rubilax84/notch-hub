import Foundation
@testable import SessionOpening
import SystemWatch
import Testing

struct WarpPanesTests {
    private struct Variables: VariableFinding {
        let value: String?
        func variable(_ name: String, of processID: Int32) -> String? { name == "WARP_FOCUS_URL" && processID == 5 ? value : nil }
    }

    private let pane = "0123456789abcdef0123456789abcdef"
    private func link(_ value: String?, of process: Int32 = 5, in app: String? = "dev.warp.Warp-Stable") -> String? { WarpPanes(variables: Variables(value: value)).link(to: process, in: app)?.absoluteString }

    @Test func thePaneHasALink() {
        #expect(link("warp://session/\(pane)") == "warp://session/\(pane)")
        #expect(link("warppreview://session/\(pane)", in: "dev.warp.Warp-Preview") == "warppreview://session/\(pane)")
    }

    @Test func withoutTheVariableThereIsNone() {
        #expect(link(nil) == nil && link("warp://session/\(pane)", of: 6) == nil)
    }

    /// An editor started from Warp has the variable of the pane it was started in.
    @Test(arguments: ["com.microsoft.VSCode", "dev.warp.Warp-Preview", nil]) func theLinkOfAnotherAppIsNotTaken(app: String?) {
        #expect(link("warp://session/\(pane)", in: app) == nil)
    }

    /// Whoever starts a process chooses its variables.
    @Test func nothingButAPaneIsOpened() {
        let others = ["", "file://session/\(pane)", "warq://session/\(pane)", "warp://session/", "warp://action/new_tab?path=/", "https://example.org/\(pane)", "warp://session/\(pane)0", "warp://session/\(pane.dropLast())", "warp://session/\(pane)?x=1", "warp://session/\(pane)\n", "warp://session/\(pane.uppercased())", " warp://session/\(pane)", "warp://session/a/\(pane)"]
        for other in others { #expect(link(other) == nil, "\(other)") }
    }
}
