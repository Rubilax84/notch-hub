/// How long to leave alone what keeps failing: longer each time, up to a limit.
public struct GrowingPause {
    static let first = 0.25
    static let longest = 8.0

    private var seconds = 0.0

    public init() {}

    /// `nil` when all is well: then there is no pause, and the next failure begins with the shortest one.
    public mutating func after(isFailing: Bool) -> Double? {
        seconds = isFailing ? min(max(seconds * 2, Self.first), Self.longest) : 0
        return isFailing ? seconds : nil
    }
}
