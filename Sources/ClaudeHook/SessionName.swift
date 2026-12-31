extension String {
    /// Nothing else is passed on in the place of a session's id.
    var isSessionID: Bool { wholeMatch(of: /[A-Za-z0-9_-]{1,100}/) != nil }
}
