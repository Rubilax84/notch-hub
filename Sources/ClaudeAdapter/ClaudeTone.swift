import Core

extension Question.Option.Tone {
    /// What Claude says of an option by the emoji it begins with, and only that: from its words nothing is guessed.
    init?(_ emoji: Character?) {
        // With and without the mark that gives it its colours it is the same one.
        let plain = emoji.map { String(String.UnicodeScalarView($0.unicodeScalars.filter { $0 != "\u{FE0F}" })) }
        guard let tone = Self.allCases.first(where: { tone in plain.map(tone.emoji.contains) == true }) else { return nil }
        self = tone
    }

    private var emoji: Set<String> {
        switch self {
        case .refusal: ["⛔", "🛑", "❌", "🚫", "🔴"]
        case .warning: ["\u{26A0}", "🟡", "🟠", "🚧"]
        case .approval: ["✅", "\u{2714}", "🟢"]
        case .information: ["\u{2139}", "🔵", "💡"]
        }
    }
}
