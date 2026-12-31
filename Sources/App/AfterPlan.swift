import AgentsFeature

/// How agents go on after a plan that was approved from the notch, as the user has it in the settings.
enum AfterPlan: String, CaseIterable {
    /// The card has a button for each.
    case asked
    case before, manual, auto

    var rule: PlanRule {
        switch self {
        case .asked: .asked
        case .before: .asBefore
        case .manual: .always(.manual)
        case .auto: .always(.auto)
        }
    }

    var name: String {
        switch self {
        case .asked: "Ask Each Time"
        case .before: "As Before the Plan"
        case .manual: "Manual"
        case .auto: "Auto"
        }
    }

    /// What that means.
    var detail: String {
        switch self {
        case .asked: "You choose on the card."
        case .before: "Claude goes back to its mode. If that is not known, you choose."
        case .manual: "Claude asks before each edit."
        case .auto: "Claude goes on by itself."
        }
    }
}
