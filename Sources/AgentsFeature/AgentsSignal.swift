import Core
import NotchShell

/// What agents have to tell the hub.
extension Glance {
    /// With a name: whom the user is waited for by, or who has ended last. What ended and was seen since is no news: only the hub still has it.
    init?(rows: [SessionRow]) {
        self.init(rows.filter { $0.finished?.isNews != false }.map(\.status))
        if let row = rows.first(where: { $0.status == .waiting }) ?? rows.first(where: { $0.finished?.isNews == true }), let id = row.noteID {
            note = Note(id: id, title: row.session.name, state: row.status == .waiting ? "Waiting" : "Done", color: row.status.color, stays: row.status == .waiting)
        }
    }

    /// The most urgent status speaks for all; `nil` when none has anything to say.
    init?(_ statuses: [SessionRow.Status]) {
        let order: [(SessionRow.Status, Urgency, String, String)] = [
            (.waiting, .waiting, "waiting for you", "waiting"), (.working, .ongoing, "working", "working"), (.finished, .news, "finished", "done"),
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
        let name = "\(session.id.source.key) \(session.id.value)", since = session.since.timeIntervalSince1970
        return switch status {
        case .waiting: Happening("waiting \(name)", time: .began(since), .waiting, status.color)
        case .finished where finished?.isNews == true: Happening("finished \(name)", time: .began(since), .news, status.color)
        case .working, .background, .finished, .idle, .unknown: nil
        }
    }
}

extension Attention {
    /// The front card, if there is one.
    @MainActor
    init?(_ requests: RequestStore) {
        guard let front = requests.front else { return nil }
        self.init(
            id: front.id.value, title: front.heading, detail: requests.count > 1 ? "1 of \(requests.count)" : nil,
            announcement: front.announcement
        )
    }
}
