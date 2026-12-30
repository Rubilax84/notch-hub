import CoreGraphics

struct Screen: Equatable, Identifiable {
    let id: CGDirectDisplayID
    let frame: CGRect
    var camera: Camera?
    /// A full screen app has the whole display.
    var isCovered = false

    fileprivate var surface: Surface {
        switch camera {
        case .notch(let housing): .notch(housing)
        case .island(let point): .capsule(below: point)
        case nil: .capsule(below: CGPoint(x: frame.midX, y: frame.maxY))
        }
    }

    /// Beside a notch there is room even then.
    fileprivate func canShowTheHub(_ capsule: CapsuleRule) -> Bool { surface.housing != nil || !isCovered && capsule != .never }

    /// The pointer at the very top of a display has the height of its upper edge.
    fileprivate func holds(_ pointer: CGPoint) -> Bool {
        pointer.x >= frame.minX && pointer.x < frame.maxX && pointer.y > frame.minY && pointer.y <= frame.maxY
    }
}

/// What the hub looks like on one display and where it is fastened, in screen coordinates.
enum Surface: Equatable {
    /// One piece with the camera housing, which is this large.
    case notch(CGRect)
    /// On its own, with the middle of its upper edge right under this point.
    case capsule(below: CGPoint)

    var housing: CGRect? {
        if case .notch(let housing) = self { housing } else { nil }
    }
}

/// Where the hub stands.
struct Placement: Equatable {
    var surfaces: [Screen.ID: Surface] = [:]
    /// The one display that opens for what wants attention.
    var attention: Screen.ID?
}

/// When the hub shows itself on a display without a notch. In a notch it always is.
public enum CapsuleRule: String, CaseIterable, Sendable {
    case whenBusy
    /// Only for what waits for the user.
    case whenNeeded
    /// As in a notch: also with nothing to tell, for whoever wants to open it at any time.
    case always
    /// Not even for a request: without a notch the agents ask in their own windows.
    case never

    fileprivate func shows(_ signal: HubSignal) -> Bool {
        guard signal.attention == nil else { return true }
        return switch self {
        case .whenBusy: signal.glance != nil
        case .whenNeeded: signal.glance?.urgency == .waiting
        case .always: true
        case .never: false
        }
    }
}

/// Decides which displays show the hub, and which of them opens by itself.
enum PlacementPolicy {
    /// Whether there is a display that could show the hub, if it had something to show.
    static func hasRoom(on screens: [Screen], capsule: CapsuleRule) -> Bool { screens.contains { $0.canShowTheHub(capsule) } }

    /// `current` is the display that is open for attention already: it stays that one while it can.
    static func place(on screens: [Screen], signal: HubSignal, capsule: CapsuleRule = .whenBusy, pointer: CGPoint, current: Screen.ID?) -> Placement {
        let able = screens.filter { $0.canShowTheHub(capsule) }, showsCapsules = capsule.shows(signal)
        var placement = Placement()
        for screen in able {
            let surface = screen.surface
            if showsCapsules || surface.housing != nil { placement.surfaces[screen.id] = surface }
        }
        if signal.attention != nil {
            let chosen = able.first { $0.id == current } ?? able.first { $0.holds(pointer) } ?? able.first { $0.camera != nil } ?? able.first
            placement.attention = chosen?.id
        }
        return placement
    }
}
