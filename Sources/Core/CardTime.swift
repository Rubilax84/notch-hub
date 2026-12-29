/// How long one card stands: a time of its own from when it first came to the front, but never past the moment its asker stops waiting.
struct CardTime {
    private let own: Duration
    /// Before the card has been in front, the last moment there is.
    private(set) var deadline: ContinuousClock.Instant
    private var wasInFront = false

    init(own: Duration, latest: ContinuousClock.Instant) {
        self.own = own
        deadline = latest
    }

    /// The card is in front. Only the first time counts: one that went behind another and comes again gets no second time.
    /// `true` when it has another deadline by that.
    mutating func begin(at now: ContinuousClock.Instant) -> Bool {
        guard !wasInFront else { return false }
        wasInFront = true
        let end = now.advanced(by: own)
        guard end < deadline else { return false }
        deadline = end
        return true
    }
}

/// How long the cards of each kind stand.
struct CardTimes {
    /// For leave to use a tool, and for what only tells something. An asker that has not said how long it waits is taken to wait no longer.
    let short: Duration
    /// For what has to be read and thought about: questions and plans.
    let long: Duration

    func time(of incoming: IncomingRequest, at now: ContinuousClock.Instant) -> CardTime {
        let isShort = incoming.obstacle != nil || incoming.request.ask.isLeave
        return CardTime(own: isShort ? short : long, latest: now.advanced(by: incoming.patience ?? short))
    }

    /// For a card that only says to look elsewhere: `RequestBroker.aftermath`, and how long it may wait behind others for that.
    func aftermath(of reason: NoticeReason, at now: ContinuousClock.Instant) -> CardTime {
        // What is said of a time that is up stays true for as long as the session waits. The rest is over, and is not worth waiting for.
        let wait = reason == .timeIsUp ? long : .zero
        return CardTime(own: RequestBroker.aftermath, latest: now.advanced(by: wait + RequestBroker.aftermath))
    }
}
