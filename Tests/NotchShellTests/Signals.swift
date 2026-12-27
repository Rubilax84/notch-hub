@testable import NotchShell

extension HubSignal {
    static let quiet = HubSignal(title: "Quiet")

    static func busy(_ urgency: Glance.Urgency = .ongoing, _ text: String? = "1", title: String = "Hub", attention: Attention? = nil) -> HubSignal {
        HubSignal(title: title, glance: Glance(urgency: urgency, symbol: "circle.fill", color: .blue, text: text, label: "Busy"), attention: attention)
    }
}
