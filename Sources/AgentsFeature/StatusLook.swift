import HubStyle
import SwiftUI

/// How each state of a session looks and what it is called. The symbol and the word tell what the colour does.
extension SessionRow.Status {
    var symbol: String {
        switch self {
        case .waiting: "hand.raised.fill"
        case .asking: "questionmark.bubble.fill"
        case .working: "sparkles"
        case .background: "terminal.fill"
        case .stopped: "exclamationmark"
        case .finished: "checkmark"
        case .idle: "moon.fill"
        case .unknown: "questionmark"
        }
    }

    /// Of words and of the closed notch.
    var color: Color {
        switch self {
        case .waiting, .asking: Palette.orange
        case .working, .background: Palette.cyan
        case .stopped: Palette.rose
        case .finished: Palette.green
        case .idle, .unknown: .white.opacity(0.75)
        }
    }

    /// Of the plate under the symbol.
    var plate: [Color] {
        switch self {
        case .waiting, .asking: Plate.waiting
        case .working: Plate.working
        case .background: [Color(red: 0.42, green: 0.62, blue: 0.78), Color(red: 0.24, green: 0.42, blue: 0.6)]
        case .stopped: Plate.failure
        case .finished: Plate.done
        case .idle, .unknown: Plate.quiet
        }
    }

    /// Where there is room for one.
    var word: String {
        switch self {
        case .waiting: "Waiting"
        case .asking: "Asks"
        default: title
        }
    }

    var title: String {
        switch self {
        case .waiting: "Waiting for you"
        case .asking: "Has a question"
        case .working: "Working"
        case .background: "Running in background"
        case .stopped: "Stopped"
        case .finished: "Done"
        case .idle: "Idle"
        case .unknown: "Unknown"
        }
    }
}
