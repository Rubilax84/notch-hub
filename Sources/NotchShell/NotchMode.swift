enum NotchMode: Equatable {
    case collapsed
    /// Opened by the pointer; closes when the pointer leaves.
    case peeking
    /// Opened by a click; stays until a click elsewhere.
    case pinned

    var isOpen: Bool { self != .collapsed }
}

enum NotchEvent {
    case pointerRested, pointerLeft, clicked, clickedElsewhere, dismissed
}

enum NotchModeReducer {
    static func reduce(_ mode: NotchMode, _ event: NotchEvent) -> NotchMode {
        switch (mode, event) {
        case (_, .clicked): .pinned
        case (.collapsed, .pointerRested): .peeking
        case (.peeking, .pointerLeft): .collapsed
        case (_, .clickedElsewhere), (_, .dismissed): .collapsed
        case (_, .pointerRested), (_, .pointerLeft): mode
        }
    }
}
