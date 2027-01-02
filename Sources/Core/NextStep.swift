import Foundation

/// The question an agent has ended its turn with. The agent does not wait: the next word is the user's, and it is said in the agent's own window.
public struct NextStep: Equatable, Sendable {
    public let session: Session.ID
    /// When it was said, which is before the turn ends.
    public let moment: Date
    public let question: String

    public init(session: Session.ID, moment: Date, question: String) {
        (self.session, self.moment, self.question) = (session, moment, question)
    }
}

/// One that is open: its turn is over, and the user has neither answered nor put it away.
public struct OpenQuestion: Equatable, Sendable {
    public let step: NextStep
    /// The user has not looked at the hub since.
    public var isNews: Bool

    public init(_ step: NextStep, isNews: Bool) { (self.step, self.isNews) = (step, isNews) }
}

/// The last question of each session, from when it is said until a new turn begins. It is kept in memory only.
struct NextSteps {
    static let most = 64

    private var questions: [Session.ID: OpenQuestion] = [:]
    /// Closed by the user, and still to be had back.
    private var putAway: Set<Session.ID> = []

    mutating func add(_ step: NextStep) {
        questions[step.session] = OpenQuestion(step, isNews: true)
        putAway.remove(step.session)
        if questions.count > Self.most, let oldest = questions.values.min(by: { $0.step.moment < $1.step.moment }) { questions[oldest.step.session] = nil }
        dropPutAway()
    }

    var isEmpty: Bool { questions.isEmpty }

    /// The lists tell of these now, and told of `before`. A word may come before the list has the session, so one that was said just now is kept.
    mutating func follow(_ sessions: [Session.ID: Session], after before: [Session.ID: Session], at now: Date) {
        for id in questions.keys { sessions[id].map { follow($0, after: before[id]) } }
        questions = questions.filter { sessions[$0.key] != nil || now.timeIntervalSince($0.value.step.moment) < 60 }
        dropPutAway()
    }

    /// The session goes on from `last` to `session`. With a new turn the question of the one before is answered, in whatever words.
    private mutating func follow(_ session: Session, after last: Session?) {
        guard let last, last.activity.isRest, last.since != session.since, let question = questions[session.id] else { return }
        switch session.activity {
        case .working, .waiting: if question.step.moment < session.since { questions[session.id] = nil }
        // Another turn was so short that no list told of it. A command that was still running and is over now is none.
        case .idle, .background: if last.activity == .idle, question.step.moment < last.since { questions[session.id] = nil }
        case .unknown: break
        }
    }

    /// `nil` while the turn goes on: until then the agent may still do something.
    func open(_ session: Session) -> OpenQuestion? { session.activity.isRest && !putAway.contains(session.id) ? questions[session.id] : nil }

    mutating func markSeen(_ ids: some Sequence<Session.ID>) {
        for id in ids { questions[id]?.isNews = false }
    }

    var hasPutAway: Bool { !putAway.isEmpty }

    /// A later question than that is not what the user has seen.
    mutating func putAway(_ step: NextStep) {
        if questions[step.session]?.step.moment == step.moment { putAway.insert(step.session) }
    }

    mutating func bringBack() { putAway = [] }

    /// Its turn was broken off: nobody is asked any more.
    mutating func forget(_ session: Session.ID) {
        questions[session] = nil
        putAway.remove(session)
    }

    private mutating func dropPutAway() { putAway = putAway.filter { questions[$0] != nil } }
}

private extension Session.Activity {
    /// The agent has said what it had to say.
    var isRest: Bool { self == .idle || self == .background }
}
