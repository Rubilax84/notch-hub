/// Keeps a click from landing on something that has just taken the place of what the user was looking at.
/// `ID` tells what the user was looking at.
public struct ClickGate<ID: Equatable> {
    /// How long the buttons are dead after a change.
    public static var pause: Duration { .milliseconds(400) }

    private enum Press: Equatable {
        case on(ID)
        /// Began while the buttons were dead, or something changed under it.
        case spoiled
    }

    private var liveFrom: ContinuousClock.Instant?
    private var press: Press?

    public init() {}

    /// The front card, its layout or its display is another one now.
    public mutating func changed(at now: ContinuousClock.Instant) {
        liveFrom = now + Self.pause
        if press != nil { press = .spoiled }
    }

    public mutating func pressed(on id: ID, at now: ContinuousClock.Instant) {
        press = isLive(at: now) ? .on(id) : .spoiled
    }

    /// The mouse is up again, whether that was a click or not.
    public mutating func pressEnded() { press = nil }

    /// Without a press it comes from the keyboard or from VoiceOver, which name the button they mean.
    public mutating func takesClick(on id: ID, at now: ContinuousClock.Instant) -> Bool {
        defer { press = nil }
        return isLive(at: now) && (press == nil || press == .on(id))
    }

    private func isLive(at now: ContinuousClock.Instant) -> Bool { liveFrom.map { now >= $0 } ?? true }
}
