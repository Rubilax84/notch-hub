/// What the user has said to a request.
public enum Answer: Equatable, Sendable {
    case allow, deny
    case chosen(Choices)
    /// Never without how it goes on: a yes to a plan must not let edits through that nobody has said yes to.
    case approvePlan(WorkMode)
    case keepPlanning

    /// Whether it is one to what was asked. An answer to anything else is never passed on.
    func fits(_ ask: Ask) -> Bool {
        switch (self, ask) {
        case (.allow, .leave), (.deny, .leave), (.approvePlan, .plan), (.keepPlanning, .plan): true
        case (.chosen(let choices), .questions(let questions)): choices.questions == questions
        case (.allow, _), (.deny, _), (.chosen, _), (.approvePlan, _), (.keepPlanning, _): false
        }
    }
}

/// What was chosen of each question. There is none with a question left open, nor with an option that the question does not have.
public struct Choices: Equatable, Sendable {
    public let questions: [Question]
    /// For each question the places of its options, in their order.
    public let places: [[Int]]

    public init?(_ places: [Set<Int>], of questions: [Question]) {
        guard !questions.isEmpty, places.count == questions.count,
              zip(places, questions).allSatisfy({ chosen, question in
                  !chosen.isEmpty && (chosen.count == 1 || question.takesSeveral) && chosen.allSatisfy(question.options.indices.contains)
              })
        else { return nil }
        self.questions = questions
        self.places = places.map { $0.sorted() }
    }
}
