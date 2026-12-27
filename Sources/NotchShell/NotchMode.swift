struct NotchMode: Equatable {
    enum Overview: Equatable {
        case closed
        /// Opened by the pointer; closes when the pointer leaves.
        case peeking
        /// Opened by a click; stays until a click elsewhere.
        case pinned
    }

    /// What the user has opened. While something wants attention it waits underneath and comes back afterwards.
    var overview: Overview
    /// Opened by itself. Neither the pointer nor a click elsewhere closes it: what it shows has to be dealt with.
    var isAttending = false

    static let collapsed = NotchMode(overview: .closed)
    static let peeking = NotchMode(overview: .peeking)
    static let pinned = NotchMode(overview: .pinned)

    var isOpen: Bool { isAttending || overview != .closed }
    var page: HubPage { isAttending ? .attention : .overview }
}

/// Which of its two contents an open surface shows.
public enum HubPage: Equatable, Sendable {
    case overview, attention
}

enum NotchEvent {
    case pointerRested, pointerLeft, clicked, clickedElsewhere, dismissed
    /// Something wants attention on this display, and later no more.
    case called, released
}

enum NotchModeReducer {
    static func reduce(_ mode: NotchMode, _ event: NotchEvent) -> NotchMode {
        var next = mode
        switch event {
        case .called: next.isAttending = true
        case .released: next.isAttending = false
        case .clicked where !mode.isAttending: next.overview = .pinned
        case .pointerRested where !mode.isAttending && mode.overview == .closed: next.overview = .peeking
        case .pointerLeft where mode.overview == .peeking: next.overview = .closed
        case .clickedElsewhere, .dismissed: next.overview = .closed
        case .clicked, .pointerRested, .pointerLeft: break
        }
        return next
    }
}
