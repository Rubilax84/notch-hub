import Core

/// How a card names what is asked, of each kind. None of the words says what became of it.
struct AskWords {
    /// In the narrow place beside the camera.
    let heading: String
    /// What the agent does, after its name, and what it did once the card is over.
    let present: String
    let past: String
    /// Said aloud to everyone in the room: that something is asked, never what.
    let aloud: String

    /// `tool` where its name fits into a title.
    init(_ ask: Ask, tool: String?) {
        switch ask {
        case .leave:
            heading = "Permission"
            present = tool.map { "asks to use \($0)" } ?? "asks for permission"
            past = tool.map { "asked to use \($0)" } ?? "asked for permission"
            aloud = "asks for permission"
        case .questions(let questions):
            let words = questions.count == 1 ? "a question" : "\(questions.count) questions"
            heading = questions.count == 1 ? "Question" : "Questions"
            present = "has \(words) for you"
            past = "had \(words) for you"
            aloud = "has a question for you"
        case .plan:
            heading = "Plan"
            present = "has a plan for you to approve"
            past = "had a plan for you to approve"
            aloud = "has a plan for you"
        }
    }
}
