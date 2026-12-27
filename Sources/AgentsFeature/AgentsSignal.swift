import Core
import NotchShell
import SwiftUI

/// What agents have to tell the hub.
extension Glance {
    /// The most urgent status speaks for all; `nil` when none has anything to say.
    init?(_ statuses: [SessionRow.Status]) {
        let order: [(SessionRow.Status, Urgency, String)] = [
            (.waiting, .waiting, "waiting for you"), (.working, .ongoing, "working"), (.finished, .news, "finished"),
        ]
        for (status, urgency, words) in order {
            let count = statuses.count { $0 == status }
            if count > 0 {
                self.init(
                    urgency: urgency, symbol: status.symbol, color: status.color, text: count.formatted(),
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

extension SessionRow.Status {
    var symbol: String {
        switch self {
        case .waiting: "exclamationmark.circle.fill"
        case .working: "ellipsis.circle.fill"
        case .finished: "checkmark.circle.fill"
        case .idle: "circle"
        case .unknown: "questionmark.circle"
        }
    }

    var color: Color {
        switch self {
        case .waiting: .orange
        case .working: .blue
        case .finished: .green
        case .idle, .unknown: .secondary
        }
    }
}
