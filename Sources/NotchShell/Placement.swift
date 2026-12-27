import CoreGraphics

struct Screen: Equatable, Identifiable {
    let id: CGDirectDisplayID
    let frame: CGRect
    /// The size of the camera housing, on a display that has one.
    let notch: CGSize?
    /// A full screen app has the whole display.
    var isCovered = false

    /// Beside the camera there is room even then.
    fileprivate var canShowTheHub: Bool { notch != nil || !isCovered }

    /// The pointer at the very top of a display has the height of its upper edge.
    fileprivate func holds(_ pointer: CGPoint) -> Bool {
        pointer.x >= frame.minX && pointer.x < frame.maxX && pointer.y > frame.minY && pointer.y <= frame.maxY
    }
}

/// What the hub looks like on one display.
enum Surface: Equatable {
    case notch(CGSize)
    case capsule
}

/// Where the hub stands.
struct Placement: Equatable {
    var surfaces: [Screen.ID: Surface] = [:]
    /// The one display that opens for what wants attention.
    var attention: Screen.ID?
}

/// Decides which displays show the hub, and which of them opens by itself.
enum PlacementPolicy {
    /// `current` is the display that is open for attention already: it stays that one while it can.
    static func place(on screens: [Screen], signal: HubSignal, pointer: CGPoint, current: Screen.ID?) -> Placement {
        let isBusy = signal.state != .quiet || signal.attention != nil
        var placement = Placement()
        for screen in screens where screen.canShowTheHub {
            if let notch = screen.notch {
                placement.surfaces[screen.id] = .notch(notch)
            } else if isBusy {
                placement.surfaces[screen.id] = .capsule
            }
        }
        if signal.attention != nil {
            let able = screens.filter(\.canShowTheHub)
            let chosen = able.first { $0.id == current } ?? able.first { $0.holds(pointer) } ?? able.first { $0.notch != nil } ?? able.first
            placement.attention = chosen?.id
        }
        return placement
    }
}
