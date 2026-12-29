import Core

/// Which sessions have a window that can be brought to the front. One inside of `tmux` or of an app's own helper has none, and a click on it
/// would do nothing. Each is looked for once, when its session appears.
struct SessionWindows {
    private let look: (Session) -> Bool
    private var known: [SessionRow.ID: Bool] = [:]
    /// The last one that a click did not find, until that was seen.
    private(set) var missed: Session?

    init(_ look: @escaping (Session) -> Bool) { self.look = look }

    func has(_ session: Session) -> Bool { session.id.source.computer == nil && known[Self.id(session)] != false }

    mutating func follow(_ sessions: [Session]) {
        let here = sessions.filter { $0.id.source.computer == nil }
        known = Dictionary(here.map { (Self.id($0), known[Self.id($0)] ?? look($0)) }) { first, _ in first }
        if let missed, !here.contains(where: { Self.id($0) == Self.id(missed) }) { self.missed = nil }
    }

    mutating func miss(_ session: Session) { (known[Self.id(session)], missed) = (false, session) }
    mutating func markSeen() { missed = nil }

    private static func id(_ session: Session) -> SessionRow.ID { SessionRow.ID(session: session.id, processID: session.processID) }
}
