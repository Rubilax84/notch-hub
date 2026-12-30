/// How long to wait before the next try: longer each time, and short again after a connection that has held.
struct Reconnection {
    /// No try comes sooner, whatever is told of the network.
    static let shortest = pauses[0]
    private static let pauses = [2, 5, 15, 30, 60].map(Duration.seconds)
    private static let steady = Duration.seconds(60)

    private var failures = 0

    /// Something is other than it was when the last tries failed.
    mutating func beginAnew() { failures = 0 }

    /// `lasted` is how long it was connected, `nil` when it was not.
    mutating func pause(after lasted: Duration?) -> Duration {
        if let lasted, lasted >= Self.steady { failures = 0 }
        defer { failures += 1 }
        return Self.pauses[min(failures, Self.pauses.count - 1)]
    }
}
