import Core
import NotchShell

/// What agents have to tell the hub.
extension Glance {
    /// With a name: whom the user is waited for by, or who has ended last.
    init?(rows: [SessionRow]) {
        self.init(rows.map(\.status))
        if let row = rows.first(where: { $0.status == .waiting }) {
            note = Note(id: "waiting \(row.session.id.source.key) \(row.session.id.value)", title: row.session.name, detail: row.session.id.source.called, stays: true)
        } else if let row = rows.first(where: { $0.status == .finished }) {
            note = Note(id: "finished \(row.session.id.source.key) \(row.session.id.value) \(row.session.since.timeIntervalSince1970)", title: row.session.name, detail: "Done")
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
