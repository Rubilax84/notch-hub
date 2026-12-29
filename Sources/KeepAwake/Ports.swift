/// What the Mac runs on.
public struct PowerState: Equatable, Sendable {
    /// Whether what it draws has no end: it hangs on the mains and not on a battery.
    public var isOnMains: Bool
    /// In percent. `nil` for a Mac without a battery.
    public var charge: Int?

    public init(isOnMains: Bool, charge: Int?) {
        self.isOnMains = isOnMains
        self.charge = charge
    }
}

public protocol PowerSource: Sendable {
    /// How it is now, at once, and then each change.
    func states() -> AsyncStream<PowerState>
}

/// Keeps the Mac from falling asleep by itself.
public protocol SleepBlocker {
    /// In force for as long as what is returned is kept. `nil` where macOS refuses. `reason` is read by whoever asks macOS what keeps it awake.
    func block(_ reason: String) -> (any SleepBlock)?
}

public protocol SleepBlock: AnyObject {}

/// Whether something is at work for which the Mac should stay awake, and what that is called. Only the one who makes it knows what works.
@MainActor
public protocol WorkSource {
    var words: WorkWords { get }
    /// Tells how it is now, at once, and then each change, until it is cancelled. `nil`: there is nobody who could tell.
    func follow(_ tell: @escaping @MainActor (Bool?) -> Void) async
}

public struct WorkWords: Sendable {
    /// Names the choice: "While Agents Work".
    public let choice: String
    /// "an agent is at work"
    public let presence: String
    /// "No agent is at work"
    public let absence: String
    /// What is missing when nobody can tell.
    public let silence: String

    public init(choice: String, presence: String, absence: String, silence: String) {
        self.choice = choice
        self.presence = presence
        self.absence = absence
        self.silence = silence
    }
}
