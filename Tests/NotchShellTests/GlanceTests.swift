import SwiftUI
import Testing
@testable import NotchShell

struct GlanceTests {
    private func glance(_ text: String?, _ note: Glance.Note? = nil, _ progress: Glance.Progress? = nil) -> Glance {
        Glance(urgency: .warning, symbol: "gauge", color: .yellow, text: text, label: "", note: note, progress: progress)
    }

    @Test func aFigureThatTheWordsSayIsNotSaidTwice() {
        let used = Glance.Note(id: "a", title: "Claude work", state: "93% used", color: .yellow)
        #expect(glance("93", used).besideCamera == nil)
        #expect(glance("42%", nil, Glance.Progress(0.42, .blue, id: "b", title: "Export")).besideCamera == nil)
    }

    @Test func howManyStandsBesideTheCamera() {
        let waits = Glance.Note(id: "a", title: "Checkout tests", state: "Waiting", color: .orange)
        #expect(glance("2", waits).besideCamera == "2")
        #expect(glance("93").besideCamera == "93") // the words have been told
        #expect(glance(nil, waits).besideCamera == nil)
    }
}
