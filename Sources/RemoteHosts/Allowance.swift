/// How much of something a server may send in a minute.
public struct Allowance: Sendable {
    private static let period = Duration.seconds(60)

    private let most: Int
    private var left: Int
    private var renewed: ContinuousClock.Instant

    public init(_ most: Int, from now: ContinuousClock.Instant) {
        self.most = most
        left = most
        renewed = now
    }

    /// `false` when that is too much. Then nothing is taken.
    public mutating func take(_ amount: Int = 1, at now: ContinuousClock.Instant) -> Bool {
        if now >= renewed.advanced(by: Self.period) { (left, renewed) = (most, now) }
        guard amount <= left else { return false }
        left -= amount
        return true
    }
}
