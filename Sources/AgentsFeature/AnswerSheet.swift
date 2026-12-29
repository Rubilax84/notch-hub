import Core

/// The marks on a card with questions. One question is looked at at a time.
struct AnswerSheet: Equatable {
    let questions: [Question]
    private(set) var place = 0
    private var marks: [Set<Int>]

    /// `nil` when nothing is asked.
    init?(_ questions: [Question]) {
        guard !questions.isEmpty else { return nil }
        self.questions = questions
        marks = questions.map { _ in [] }
    }

    var question: Question { questions[place] }
    var isAtFirst: Bool { place == 0 }
    var isAtLast: Bool { place == questions.count - 1 }
    /// The question that is looked at has an answer.
    var isMarked: Bool { !marks[place].isEmpty }
    /// One question that wants one option: the click on it is the answer.
    var isOneClick: Bool { questions.count == 1 && !question.takesSeveral }

    func isMarked(_ option: Int) -> Bool { marks[place].contains(option) }

    mutating func mark(_ option: Int) {
        guard question.options.indices.contains(option) else { return }
        if question.takesSeveral { marks[place].formSymmetricDifference([option]) } else { marks[place] = [option] }
    }

    /// Goes on only from a question that has its answer.
    mutating func turnOn() { if !isAtLast, isMarked { place += 1 } }
    mutating func turnBack() { if !isAtFirst { place -= 1 } }

    /// `nil` until each question has an answer.
    var choices: Choices? { Choices(marks, of: questions) }
}
