import NotchShell

extension HubSignal {
    /// What agents have to tell the shell. A request comes before everything else.
    @MainActor
    public init(sessions: AgentsStore, requests: RequestStore) {
        guard let front = requests.front else {
            self.init(sessions.rows.map(\.status))
            return
        }
        self.init(state: .waiting, count: requests.count, label: front.announcement, attention: Attention(
            id: front.id.value, title: front.heading, detail: requests.count > 1 ? "1 of \(requests.count)" : nil
        ))
    }

    /// The most urgent status speaks for all.
    init(_ statuses: [SessionRow.Status]) {
        let order: [(SessionRow.Status, HubSignal.State, String)] = [
            (.waiting, .waiting, "waiting for you"), (.working, .working, "working"), (.finished, .finished, "finished"),
        ]
        for (status, state, words) in order {
            let count = statuses.count { $0 == status }
            if count > 0 {
                self.init(state: state, count: count, label: "\(count) \(count == 1 ? "session" : "sessions") \(words)")
                return
            }
        }
        self.init(state: .quiet, count: 0, label: "Notch Hub, nothing is running")
    }
}
