import Activities
import AppKit
import HubStyle
import NotchShell
import SwiftUI

/// How an activity looks. The program chooses the symbol, the hub all the rest.
struct ActivityLook {
    let symbol: String
    /// Of the small words in the closed notch.
    let color: Color
    let plate: [Color]
    let tint: Tint
    let urgency: Glance.Urgency
    /// The state in words, and in one.
    let words: String, word: String

    init(_ activity: Activity) {
        let own: String
        switch activity.state {
        case .waiting:
            (own, words, word, urgency) = ("exclamationmark", "waits for you", "Waiting", .waiting)
            (color, plate, tint) = (Palette.orange, [Palette.orange, Palette.coral], .waiting)
        case .failed:
            (own, words, word, urgency) = ("xmark", "failed", "Failed", .news)
            (color, plate, tint) = (Palette.rose, [Palette.red, Palette.pink], .failure)
        case .working:
            (own, words, word, urgency) = ("circle.dotted", "at work", "Working", .ongoing)
            (color, plate, tint) = (Palette.sky, [Palette.sky, Palette.blue], Tint(Palette.blue, Palette.cyan))
        case .finished:
            (own, words, word, urgency) = ("checkmark", "finished", "Done", .news)
            (color, plate, tint) = (Palette.green, [Palette.mint, Palette.green], Tint(Palette.green, Palette.mint))
        }
        symbol = activity.symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) == nil ? nil : $0 } ?? own
    }
}
