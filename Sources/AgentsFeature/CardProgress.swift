import Core

/// How far the user has got with the front card: what has been read to its end and what is marked, and what a click makes of that.
struct CardProgress: Equatable {
    private let ask: Ask
    private(set) var sheet: AnswerSheet?
    /// The pages whose end has been on the screen. Only a card with several questions has more than one.
    private var read: Set<Int> = []

    init(_ ask: Ask) {
        self.ask = ask
        if case .questions(let questions) = ask { sheet = AnswerSheet(questions) }
    }

    var page: Int { sheet?.place ?? 0 }
    /// All of the page has been seen: before that there is no saying yes to it, nor choosing.
    var isRead: Bool { read.contains(page) }

    mutating func reachedEnd(of page: Int) { read.insert(page) }

    /// The answer, if the click gives one. `nil` also for what this card has no button for.
    mutating func take(_ action: CardAction) -> Answer? {
        switch (ask, action) {
        case (.leave, .allow): return isRead ? .allow : nil
        case (.leave, .deny): return .deny
        case (.plan, .approvePlan(let mode)): return isRead ? .approvePlan(mode) : nil
        case (.plan, .keepPlanning): return .keepPlanning
        case (.questions, .mark(let option, let page)):
            guard page == self.page, isRead else { return nil }
            sheet?.mark(option)
            return sheet?.isOneClick == true ? chosen : nil
        case (.questions, .next): sheet?.turnOn()
        case (.questions, .back): sheet?.turnBack()
        case (.questions, .send): return chosen
        case (.leave, _), (.plan, _), (.questions, _): break
        }
        return nil
    }

    private var chosen: Answer? { sheet?.choices.map(Answer.chosen) }
}
