/// Follows how busy the processor is and says at which level it has been for a while. A short burst says nothing, and neither does a short pause.
/// It holds no timer: each figure is a reason to look, and they come every two seconds.
public struct LevelGauge: Sendable {
    public static let patience = Duration.seconds(20)
    /// Time asleep is no time.
    public typealias Instant = SuspendingClock.Instant
    /// A build pauses for a moment now and then, so the mean of so many figures counts.
    static let figures = 3
    private static let steps = LoadLevel.allCases.filter { $0 > .usual }

    public var level: LoadLevel { told.max() ?? .usual }
    /// The steps it has been above for long enough. Each goes by its own time, so that all that is over goes at once.
    private var told: Set<LoadLevel> = []
    /// Since when it has been otherwise than told, of each step where it is.
    private var turning: [LoadLevel: Instant] = [:]
    private var recent: [Double] = []

    public init() {}

    public mutating func take(_ use: Double, at now: Instant) {
        recent = (recent + [use]).suffix(Self.figures)
        let present = LoadLevel(use: recent.reduce(0, +) / Double(recent.count))
        for step in Self.steps {
            guard (present >= step) != told.contains(step) else {
                turning[step] = nil
                continue
            }
            let since = turning[step] ?? now
            turning[step] = since
            guard now - since >= Self.patience else { continue }
            told.formSymmetricDifference([step])
            turning[step] = nil
        }
    }
}
