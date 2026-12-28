/// What all programs show now, and the limits that keep one of them from taking the place of the others.
public struct ActivityBoard: Sendable {
    public typealias Instant = ContinuousClock.Instant

    public struct Entry: Equatable, Identifiable, Sendable {
        public struct ID: Hashable, Sendable {
            public let client: String
            public let activity: String

            public init(client: String, activity: String) { (self.client, self.activity) = (client, activity) }
        }

        public let client: Client
        public let activity: Activity
        /// Whether the hub has been open since it came to this state.
        public fileprivate(set) var isSeen = false
        fileprivate let ends: Instant
        /// Counts up, so that of equals the latest comes first and none of them moves while it only goes on.
        fileprivate let order: Int
        /// Another one each time it comes to another state.
        public var change: Int { order }
        public var id: ID { ID(client: client.id, activity: activity.id) }
    }

    public static let mostOfOne = 3, most = 8, mostASecond = 10
    public static let lifetimes = Duration.seconds(1)...Duration.seconds(3600)

    private var all: [Entry.ID: Entry] = [:]
    private var messages: [String: [Instant]] = [:]
    private var count = 0

    public init() {}

    /// What matters most first.
    public var entries: [Entry] {
        all.values.sorted { a, b in
            let (first, second) = (a.activity.state.rank, b.activity.state.rank)
            return first == second ? a.order > b.order : first < second
        }
    }

    /// When the next one goes by itself.
    public var nextEnd: Instant? { all.values.map(\.ends).min() }

    /// Called for each message, before anything else is done with it. `false`: too many of them.
    public mutating func hears(_ client: Client, at now: Instant) -> Bool {
        messages = messages.compactMapValues { times in
            let recent = times.filter { now - $0 < .seconds(1) }
            return recent.isEmpty ? nil : recent
        }
        guard messages[client.id, default: []].count < Self.mostASecond else { return false }
        messages[client.id, default: []].append(now)
        return true
    }

    /// `false`: there is no room for one more.
    @discardableResult
    public mutating func show(_ activity: Activity, of client: Client, for lifetime: Duration, at now: Instant) -> Bool {
        removeEnded(at: now)
        let id = Entry.ID(client: client.id, activity: activity.id), old = all[id]
        guard old != nil || all.count < Self.most && all.values.count(where: { $0.client.id == client.id }) < Self.mostOfOne else { return false }
        let goesOn = old?.activity.state == activity.state
        count += 1
        let ends = now + min(max(lifetime, Self.lifetimes.lowerBound), Self.lifetimes.upperBound)
        all[id] = Entry(client: client, activity: activity, isSeen: goesOn && old!.isSeen, ends: ends, order: goesOn ? old!.order : count)
        return true
    }

    public mutating func end(_ id: String, of client: Client) { all[Entry.ID(client: client.id, activity: id)] = nil }
    public mutating func removeAll(of client: Client) { all = all.filter { $0.value.client.id != client.id } }
    public mutating func removeEnded(at now: Instant) { all = all.filter { $0.value.ends > now } }
    public mutating func markSeen() { for id in all.keys { all[id]!.isSeen = true } }
}

private extension Activity.State {
    var rank: Int { Self.allCases.firstIndex(of: self)! }
}
