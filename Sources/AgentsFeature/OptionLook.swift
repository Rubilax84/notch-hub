import Core
import HubStyle
import SwiftUI

/// What an option says of itself beside its words: by a quiet colour, by a word for VoiceOver, and by a symbol only for whoever has asked
/// macOS not to tell things by colour alone.
extension Question.Option.Tone {
    var color: Color {
        switch self {
        case .refusal: Palette.red
        case .warning: Palette.yellow
        case .approval: Palette.green
        case .information: Palette.blue
        }
    }

    var symbol: String {
        switch self {
        case .refusal: "xmark.octagon.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .approval: "checkmark.circle.fill"
        case .information: "info.circle.fill"
        }
    }

    var word: String {
        switch self {
        case .refusal: "Stop"
        case .warning: "Warning"
        case .approval: "Good"
        case .information: "Information"
        }
    }
}

extension Question.Option {
    /// All of it, in the order in which it is seen.
    var spoken: String { [tone?.word, label, detail.isEmpty ? nil : detail].compactMap(\.self).joined(separator: ", ") }
}
