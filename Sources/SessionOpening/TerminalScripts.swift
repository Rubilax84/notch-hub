/// iTerm2, from `iTerm2.sdef` in the app.
struct ITermScript: TerminalScript {
    let app = "com.googlecode.iterm2"
    let name = "iTerm"
    let terminal = "Stty".code
    private let tab = "Trmt".code
    var places: ScriptObject { .every("Trms".code, of: .every(tab, of: .every(.window))) }

    func show(_ session: ScriptObject, _ line: EventLine) throws(EventFailure) -> Bool {
        // It is named with its tab and window, and by an id: the order of the windows may change meanwhile.
        guard let tab = session.owner, let window = tab.owner, tab.kind == self.tab, window.kind == .window else { return false }
        try line.takeOutOfDock(window)
        for each in [tab, session, window] { try line.tell(each, "Itrm".code, "slct".code) }
        return true
    }
}

/// The Terminal of macOS, from `sdef /System/Applications/Utilities/Terminal.app`. It has no splits with a terminal of their own.
struct TerminalAppScript: TerminalScript {
    let app = "com.apple.Terminal"
    let name = "Terminal"
    let terminal = "ttty".code
    private let tab = "ttab".code
    var places: ScriptObject { .every(tab, of: .every(.window)) }

    func show(_ tab: ScriptObject, _ line: EventLine) throws(EventFailure) -> Bool {
        guard let window = tab.owner, tab.kind == self.tab, window.kind == .window else { return false }
        try line.takeOutOfDock(window)
        // Each tab may be told of as a window of its own, which is always "selected": only the second brings it before the others then.
        try line.set(tab.property("tbsl".code), true)
        try line.set(window.property("pisf".code), true)
        return true
    }
}

/// Ghostty, from `macos/Ghostty.sdef` in its source. It tells the terminal since 1.4.
struct GhosttyScript: TerminalScript {
    let app = "com.mitchellh.ghostty"
    let name = "Ghostty"
    let terminal = "Gtty".code
    private let surface = "Gtrm".code
    var places: ScriptObject { .every(surface) }

    /// One event: Ghostty itself chooses the tab and the split and brings the window to the front.
    func show(_ surface: ScriptObject, _ line: EventLine) throws(EventFailure) -> Bool {
        guard surface.kind == self.surface else { return false }
        try line.tell(surface, "Ghst".code, "Fcus".code)
        return true
    }
}

private extension ScriptObject.Code {
    static let window = "cwin".code
}

private extension EventLine {
    func takeOutOfDock(_ window: ScriptObject) throws(EventFailure) {
        let isMinimised = window.property("pmnd".code)
        if try get(isMinimised).booleanValue { try set(isMinimised, false) }
    }
}
