import Core

extension String {
    /// Whether it looks like the id of a session: those of Claude and Codex are UUIDs, and no hook passes on anything else in the place of one.
    /// A request with another is shown all the same; only nothing is kept of its session.
    public var isSessionID: Bool { wholeMatch(of: /[A-Za-z0-9_-]{1,100}/) != nil }
}

extension Array {
    /// Keeps the latest of each session, in the order in which it was told. Each computer has `most` places of its own, so that one with many sessions
    /// does not push out those of another.
    public mutating func keep(_ latest: Element, of session: (Element) -> SessionID, most: Int) {
        let id = session(latest)
        removeAll { session($0) == id }
        append(latest)
        func isThere(_ element: Element) -> Bool { session(element).source.computer == id.source.computer }
        if count(where: isThere) > most, let oldest = firstIndex(where: isThere) { remove(at: oldest) }
    }
}
