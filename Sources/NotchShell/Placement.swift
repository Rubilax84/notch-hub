import CoreGraphics

struct Screen: Equatable, Identifiable {
    let id: CGDirectDisplayID
    let frame: CGRect
    /// The size of the camera housing, on a display that has one.
    let notch: CGSize?
    /// A full screen app has the whole display.
    var isCovered = false
}

/// What the hub looks like on one display.
enum Surface: Equatable {
    case notch(CGSize)
    case capsule
}

/// Decides which displays show the hub.
enum PlacementPolicy {
    static func place(on screens: [Screen], state: HubSignal.State) -> [Screen.ID: Surface] {
        screens.reduce(into: [:]) { result, screen in
            if let notch = screen.notch {
                result[screen.id] = .notch(notch)
            } else if state != .quiet, !screen.isCovered {
                result[screen.id] = .capsule
            }
        }
    }
}
