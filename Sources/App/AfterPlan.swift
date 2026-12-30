import Core

/// How agents go on after a plan that was approved from the notch, as the user has it in the settings.
enum AfterPlan: String, CaseIterable {
    /// The card has a button for each.
    case asked, manual, auto

    var mode: WorkMode? {
        switch self {
        case .asked: nil
        case .manual: .manual
        case .auto: .auto
        }
    }

    var name: String {
        switch self {
        case .asked: "Ask Each Time"
        case .manual: "Manual"
        case .auto: "Auto"
        }
    }

    /// What that means.
    var detail: String {
        switch self {
        case .asked: "You choose on the card."
        case .manual: "Claude asks before each edit."
        case .auto: "Claude goes on by itself."
        }
    }
}
