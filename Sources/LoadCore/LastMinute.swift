/// How busy the processor was during the last minute. Where nobody looked there is a gap.
public struct LastMinute: Sendable {
    /// Time asleep counts: what was before it is not the last minute any more.
    public typealias Instant = ContinuousClock.Instant

    public struct Point: Equatable, Sendable {
        /// 0 a minute before the last point, 1 at the last one. Below 0 is the point the line comes from at the left edge.
        public var place: Double
        public var use: Double
    }

    static let length = Duration.seconds(60)
    /// More than one missed sample.
    static let gap = Duration.seconds(5)

    private var points: [(time: Instant, use: Double)] = []

    public init() {}

    /// Nothing has come for longer than a point takes.
    public func isLate(at now: Instant) -> Bool { points.last.map { now - $0.time > Self.gap / 2 } ?? true }

    public mutating func add(_ use: Double, at now: Instant) {
        points.removeFirst(firstNeeded(at: now))
        points.append((now, use))
    }

    /// The last point before the minute is needed too while the line goes on from it. Without it the line would begin a little inside.
    private func firstNeeded(at now: Instant) -> Int {
        guard let inside = points.firstIndex(where: { now - $0.time <= Self.length }) else { return points.endIndex }
        guard inside > 0, now - points[inside].time < Self.length, points[inside].time - points[inside - 1].time <= Self.gap else { return inside }
        return inside - 1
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
