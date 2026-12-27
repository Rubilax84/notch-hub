/// Says that the Mac chokes only when it has for a while, and takes it back only when it has been calm for as long.
/// It holds no timer: `due` tells when to ask again.
public struct StrainGauge: Sendable {
    public static let patience = Duration.seconds(20)
    /// Time asleep is no time: a Mac that was hot when it was closed is not choking when it is opened.
    public typealias Instant = SuspendingClock.Instant

    /// What to show.
    public private(set) var shown: Strain?
    private var present: Set<Strain> = []
    /// Since when it has been otherwise than shown.
    private var since: Instant?

    public init() {}

    public var due: Instant? { since.map { $0 + Self.patience } }

    public mutating func take(_ strains: Set<Strain>, at now: Instant) {
        look(at: now) // it may have become due before this news came
        present = strains
        if (shown == nil) == strains.isEmpty {
            since = nil
        } else if since == nil {
            since = now
        }
        // One reason in place of another only when the first is over.
        if let reason = shown, !strains.isEmpty, !strains.contains(reason) { shown = Self.worst(strains) }
    }

    /// When it is due.
    public mutating func look(at now: Instant) {
        guard let due, now >= due, (shown == nil) != present.isEmpty else { return }
        shown = shown == nil ? Self.worst(present) : nil
        since = nil
    }

    private static func worst(_ strains: Set<Strain>) -> Strain? { Strain.allCases.first(where: strains.contains) }
}
