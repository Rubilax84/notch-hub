import NotchShell

/// Where the hub is and how it opens, for somebody who has just started it and sees nothing of it.
enum WayIn {
    static func words(hasNotch: Bool, _ capsule: CapsuleRule) -> String {
        if hasNotch { return "Rest the pointer on the notch to open the hub." }
        return switch capsule {
        case .always: "Rest the pointer on the capsule to open the hub."
        case .whenBusy: "The hub shows at the top of the display when something goes on."
        case .whenNeeded: "The hub shows at the top of the display when you are needed."
        case .never: "No display here has a notch, so the hub is not shown and agents ask in their own windows."
        }
    }
}
