/// How busy the processor was during the last minute. Where nobody looked there is a gap.
public struct LastMinute: Sendable {
    public typealias Instant = SuspendingClock.Instant

    public struct Point: Equatable, Sendable {
        /// 0 a minute before the last point, 1 at the last one.
        public var place: Double
        public var use: Double
    }

    static let length = Duration.seconds(60)
    /// More than one missed sample.
    static let gap = Duration.seconds(3)

    private var points: [(time: Instant, use: Double)] = []

    public init() {}

    public mutating func add(_ use: Double, at now: Instant) {
        points.removeAll { now - $0.time > Self.length }
        points.append((now, use))
    }

    /// Lines without a gap in them.
    public var lines: [[Point]] {
        guard let last = points.last else { return [] }
        var lines: [[Point]] = [], before: Instant?
        for (time, use) in points {
            let point = Point(place: 1 - (last.time - time) / Self.length, use: use)
            if let before, time - before <= Self.gap { lines[lines.count - 1].append(point) } else { lines.append([point]) }
            before = time
        }
        return lines
    }
}
