import Core
import SpokenWords

/// What the voice says of a card: who asks, and what kind of thing for. Never what the agent has written, but for a command of a short list and for
/// what a question is about, where that is a name that may be said.
extension CardFace {
    /// `nil` for a card that only tells what became of a request.
    var spoken: Spoken? {
        let isNamed: Bool
        switch kind {
        case .request, .sending, .notice(.needsMoreThanYesOrNo): isNamed = true
        case .notice(.unreadable), .notice(.tooLong), .notice(.unprovenClient), .notice(.notAllTold): isNamed = false
        case .notice(.checkInAgent), .notice(.timeIsUp), .unconfirmed: return nil
        }
        return Spoken(.needed, of: request.session?.spokenSubject, crowd: .waiting) { [request] in
            let place = request.source.spokenPlace(of: request.folder)
            switch request.ask {
            case .leave(let parts):
                let words = kind == .notice(.needsMoreThanYesOrNo) ? "has a question" : Self.words(for: request.tool, parts, isNamed: isNamed)
                return SpokenPhrase("\(agent) \(words)", place)
            case .questions(let questions): return Self.phrase(agent, questions, place)
            case .plan: return SpokenPhrase("\(agent) has a plan ready", place)
            }
        }
    }

    private static func phrase(_ agent: String, _ questions: [Question], _ place: String?) -> SpokenPhrase {
        guard questions.count == 1 else { return SpokenPhrase("\(agent) has \(["two", "three", "four"][min(max(questions.count, 2), 4) - 2]) questions", place) }
        let words = "\(agent) has a question", topic = SpokenName(questions[0].topic).map { " about \($0.words)" } ?? ""
        return SpokenPhrase(named: SpokenPhrase(words + topic, place).named, bare: "\(words).")
    }

    /// `isNamed`: all of it is known, so that the command can be named.
    private static func words(for tool: String?, _ parts: [PermissionRequest.Part], isNamed: Bool) -> String {
        switch tool {
        case "Bash":
            let command = isNamed ? parts.first { $0.label == "command" }.flatMap { SpokenCommand($0.text) } : nil
            return command.map { "is asking to \($0.words)" } ?? "wants to run a command"
        case "Edit", "MultiEdit", "Write", "NotebookEdit": return "wants to edit a file"
        case "apply_patch": return "wants to edit files"
        case "Read": return "wants to read a file"
        case "WebFetch": return "wants to fetch a web page"
        case "WebSearch": return "wants to search the web"
        case nil: return "needs you"
        default: return "wants to use a tool"
        }
    }
}
