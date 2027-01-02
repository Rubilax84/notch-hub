import Core
import HubStyle
import NotchShell

/// What agents have to tell the hub.
extension Glance {
    /// With a name: whom the user is waited for by, or who was stopped or has ended last. What was seen since is no news: only the hub still has it.
    init?(rows: [SessionRow]) {
        self.init(rows.filter { !$0.hasResult || $0.isNews }.map(\.status))
        // The rows come in this order, those that ask before those that were stopped, and these before those that are done.
        if let row = rows.first(where: { $0.status == .waiting }) ?? rows.first(where: \.isNews), let id = row.noteID {
            let waits = row.status == .waiting
            note = Note(id: id, title: row.session.name, state: row.status.word, color: row.status.color, stays: waits, since: waits ? row.session.knownSince : nil)
        }
    }

    /// The most urgent status speaks for all; `nil` when none has anything to say.
    init?(_ statuses: [SessionRow.Status]) {
        let order: [(SessionRow.Status, Urgency, String, String)] = [
            (.waiting, .waiting, "waiting for you", "waiting"), (.asking, .waiting, "with a question for you", "asking"), (.stopped, .warning, "stopped", "stopped"), (.working, .ongoing, "working", "working"), (.finished, .news, "finished", "done"),
        ]
        for (status, urgency, words, word) in order {
            let count = statuses.count { $0 == status }
            if count > 0 {
                self.init(
                    urgency: urgency, symbol: status.symbol, color: status.color, text: count.formatted(), words: "\(count) \(word)",
                    label: "\(count) \(count == 1 ? "session" : "sessions") \(words)"
                )
                return
            }
        }
        return nil
    }
}

extension SessionRow {
    /// `nil` where there is nothing to tell. The same session waits, and ends, more than once.
    var noteID: String? { happening.map { "\($0.what) \(session.since.timeIntervalSince1970)" } }

    var happening: Happening? {
        let name = session.id.spokenSubject, since = session.since.timeIntervalSince1970
        return switch status {
        case .waiting: Happening("waiting \(name)", time: .began(since), .waiting, status.color, spoken: spoken, phone: phone)
        // It has ended all the same, so it lights up once and does not glow for as long as nobody answers.
        case .asking where isNews: Happening("asks \(name)", time: .began(question?.step.moment.timeIntervalSince1970 ?? since), .news, status.color, spoken: spoken, phone: phone)
        case .stopped where finished?.isNews == true: Happening("stopped \(name)", time: .began(since), .failure, Palette.red, spoken: spoken, phone: phone)
        case .finished where finished?.isNews == true: Happening("finished \(name)", time: .began(since), .news, status.color, spoken: spoken)
        case .asking, .working, .background, .stopped, .finished, .idle, .unknown: nil
        }
    }
}

extension Attention {
    /// The front card, if there is one.
    @MainActor
    init?(_ requests: RequestStore, of sessions: AgentsStore) {
        guard let front = requests.front else { return nil }
        self.init(
            id: front.id.value, title: front.heading, detail: requests.count > 1 ? "1 of \(requests.count)" : nil,
            announcement: front.announcement, spoken: front.spoken, phone: front.phone(of: sessions.session(front.request.session))
        )
    }
}
