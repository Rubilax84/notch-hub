import Activities
import AppKit
import HubStyle
import NotchShell
import SwiftUI

/// How an activity looks. The program chooses the symbol, the hub all the rest.
struct ActivityLook {
    let symbol: String
    let color: Color
    let plate: [Color]
    let tint: Tint
    let urgency: Glance.Urgency
    /// The state in words.
    let words: String

    init(_ activity: Activity) {
        let own: String
        switch activity.state {
        case .waiting:
            (own, words, urgency) = ("exclamationmark", "waits for you", .waiting)
            (color, plate, tint) = (Palette.orange, [Palette.orange, Palette.coral], .waiting)
        case .failed:
            (own, words, urgency) = ("xmark", "failed", .news)
            (color, plate, tint) = (Palette.red, [Palette.red, Palette.pink], .failure)
        case .working:
            (own, words, urgency) = ("circle.dotted", "at work", .ongoing)
            (color, plate, tint) = (Palette.sky, [Palette.sky, Palette.blue], Tint(Palette.blue, Palette.cyan))
        case .finished:
            (own, words, urgency) = ("checkmark", "finished", .news)
            (color, plate, tint) = (Palette.green, [Palette.mint, Palette.green], Tint(Palette.green, Palette.mint))
        }
        symbol = activity.symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) == nil ? nil : $0 } ?? own
    }
}
