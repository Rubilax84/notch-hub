import Foundation

/// What has been seen of a request's session since the request came.
struct SessionSighting {
    enum Change: Equatable { case none, leftWaiting, ended }

    private let session: Session.ID?
    private let arrived: Date
    private var isKnown = false
    private var isWaiting = false

    init(session: Session.ID?, arrived: Date) {
        self.session = session
        self.arrived = arrived
    }

    mutating func see(_ sessions: [Session]) -> Change {
        let mine = sessions.filter { $0.id == session }
        guard let latest = mine.max(by: { $0.since < $1.since }) else {
            // A request may arrive before its session is known, so only a session once seen can end.
            return isKnown ? .ended : .none
        }
        isKnown = true
        let wasWaiting = isWaiting
        isWaiting = mine.contains { $0.activity == .waiting }
        // What began before the request came is the end of an earlier wait, told late.
        return wasWaiting && !isWaiting && latest.since >= arrived ? .leftWaiting : .none
    }
}
