import Foundation

/// The only owner of open requests. It may fail to answer one, but it never answers wrongly.
///
/// Whatever ends a request takes it out of `open` before anything is awaited, so each is ended once,
/// by whoever came first, and an answer is written at most once.
public actor RequestBroker {
    /// One run of `follow`: what came by it goes with it.
    private typealias Origin = UUID

    private struct Entry {
        var card: RequestCard
        let reply: any ReplyChannel
        /// `nil` when it was handed in by itself.
        let origin: Origin?
        var sighting: SessionSighting
        var time: CardTime
        var expiry: Task<Void, Never>
    }

    /// In the order in which they get to the front: `place`. Which one is there now: `inOrderOfShowing`.
    private var open: [Entry] = []
    private var sessions: [AgentSource: [Session]] = [:]
    private var watchers: [Int: AsyncStream<[RequestCard]>.Continuation] = [:]
    private var nextWatcher = 0
    /// How long a card stands that tells the user to look elsewhere: it asks nothing any more, and it is in the way of what does.
    public static let aftermath = Duration.seconds(8)
    /// More than these of one source nobody goes through. Its agents ask by themselves then.
    static let most = 64
    /// What the end of a card may be late by, for macOS to do it together with other work.
    private static let tolerance = Duration.milliseconds(100)
    public private(set) var isAccepting: Bool
    private let times: CardTimes
    private let now: @Sendable () -> ContinuousClock.Instant
    private let sleep: @Sendable (ContinuousClock.Instant) async throws -> Void

    /// `lifetime` is how long a card stands once it is in front, `readingTime` one with questions or a plan. None stands longer than its asker waits.
    public init<C: Clock>(
        lifetime: Duration = .seconds(60), readingTime: Duration = .seconds(600), isAccepting: Bool = true, clock: C = ContinuousClock()
    ) where C.Instant == ContinuousClock.Instant {
        times = CardTimes(short: lifetime, long: readingTime)
        self.isAccepting = isAccepting
        now = { clock.now }
        sleep = { try await clock.sleep(until: $0, tolerance: Self.tolerance) }
    }

    /// Every element is the whole list, in the order in which they get to the front.
    public func snapshots() -> AsyncStream<[RequestCard]> {
        let (stream, continuation) = AsyncStream.makeStream(of: [RequestCard].self, bufferingPolicy: .bufferingNewest(1))
        let id = nextWatcher
        nextWatcher += 1
        watchers[id] = continuation
        continuation.onTermination = { [weak self] _ in Task { await self?.forget(watcher: id) } }
        continuation.yield(open.map(\.card))
        return stream
    }

    /// Runs for as long as the source does. Nobody it has brought can be answered after it; what others have brought stays.
    public func follow(_ source: some RequestSource) async {
        let origin = Origin()
        for await event in source.events() {
            switch event {
            case .arrived(let request): admit(request, from: origin)
            case .closed(let id): close(id, from: origin)
            }
        }
        end { $0.origin == origin }
    }

    /// While it does not accept, every request goes back to its agent at once, those that are open as well. In one step, so that none slips in
    /// between. The sessions known so far are forgotten: they may be old by the time it accepts again.
    public func setAccepting(_ isAccepting: Bool) {
        self.isAccepting = isAccepting
        guard !isAccepting else { return }
        sessions = [:]
        releaseAll()
    }

    public func admit(_ incoming: IncomingRequest) { admit(incoming, from: nil) }

    private func admit(_ incoming: IncomingRequest, from origin: Origin?) {
        guard isAccepting, index(of: incoming.id) == nil, open.count(where: { $0.card.request.source == incoming.request.source }) < Self.most
        else { return incoming.reply.release() }
        // A notice keeps nobody waiting, but it stands no longer than what can be answered: by then the agent has asked by itself.
        let time = times.time(of: incoming, at: now())
        var sighting = SessionSighting(session: incoming.request.session, arrived: incoming.arrived)
        _ = sighting.see(sessions[incoming.request.source] ?? [])
        let kind: CardKind = incoming.obstacle.map { .notice($0) } ?? .answerable(deadline: time.deadline)
        if incoming.obstacle != nil { incoming.reply.release() }
        open.insert(Entry(
            card: RequestCard(id: incoming.id, request: incoming.request, kind: kind),
            reply: incoming.reply, origin: origin, sighting: sighting, time: time, expiry: expiry(of: incoming.id, at: time.deadline)
        ), at: open.map(\.card).place(for: incoming.request.source))
        publish()
    }

    public func decide(_ id: RequestID, _ answer: Answer) async -> Delivery {
        guard let index = index(of: id), case .answerable(let deadline) = open[index].card.kind else { return .gone }
        // The timer may be late, after a sleep of the Mac for one. An answer to something else is none: the agent's own window decides.
        guard now() < deadline, answer.fits(open[index].card.request.ask) else {
            end { $0.card.id == id }
            return .gone
        }
        let entry = open.remove(at: index)
        entry.expiry.cancel()
        publish()
        return await entry.reply.send(answer)
    }

    /// Takes the card away and lets the agent's own window decide.
    public func leaveToAgent(_ id: RequestID) {
        end { $0.card.id == id }
    }

    /// For the moments when nobody can be looking at the cards: sleep, a locked screen.
    public func releaseAll() {
        end { _ in true }
    }

    /// `latest` are all the sessions of `source`. They say nothing about a request of another one.
    public func update(_ latest: [Session], of source: AgentSource) {
        sessions[source] = latest
        var ended: Set<RequestID> = []
        for index in open.indices where open[index].card.request.source == source {
            switch (open[index].sighting.see(latest), open[index].card.kind) {
            case (.leftWaiting, .answerable): turnIntoNotice(index, .checkInAgent)
            // The agent asked, and the session goes on: the notice has done its work.
            case (.leftWaiting, .notice), (.goesOn, .notice(.checkInAgent)), (.ended, _): ended.insert(open[index].card.id)
            case (.none, _), (.goesOn, _): break
            }
        }
        end { ended.contains($0.card.id) }
    }

    /// A notice has let its asker go itself, so its closed connection says nothing.
    private func close(_ id: RequestID, from origin: Origin) {
        end { entry in
            guard case .answerable = entry.card.kind else { return false }
            return entry.card.id == id && entry.origin == origin
        }
    }

    private func turnIntoNotice(_ index: Int, _ reason: NoticeReason) {
        open[index].card.kind = .notice(reason)
        open[index].reply.release()
        open[index].time = times.aftermath(of: reason, at: now())
        renewExpiry(index)
        publish()
    }

    /// The time of a card runs from here on.
    private func beginFront() {
        guard let front = open.map(\.card).inOrderOfShowing.first, let index = index(of: front.id), open[index].time.begin(at: now()) else { return }
        if front.kind.isAnswerable { open[index].card.kind = .answerable(deadline: open[index].time.deadline) }
        renewExpiry(index)
    }

    private func renewExpiry(_ index: Int) {
        open[index].expiry.cancel()
        open[index].expiry = expiry(of: open[index].card.id, at: open[index].time.deadline)
    }

    private func end(where isOver: (Entry) -> Bool) {
        let over = open.filter(isOver)
        guard !over.isEmpty else { return }
        open.removeAll(where: isOver)
        for entry in over {
            entry.expiry.cancel()
            entry.reply.release()
        }
        publish()
    }

    private func expiry(of id: RequestID, at deadline: ContinuousClock.Instant) -> Task<Void, Never> {
        Task { [sleep, weak self] in
            guard (try? await sleep(deadline)) != nil else { return }
            await self?.expire(id)
        }
    }

    /// Runs in the timer's own task: a timer called off after it had fired must not end what came in its place.
    private func expire(_ id: RequestID) {
        guard !Task.isCancelled, let index = index(of: id) else { return }
        // Whoever was reading is told where it goes on.
        if open[index].card.kind.isAnswerable, !open[index].card.request.ask.isLeave { return turnIntoNotice(index, .timeIsUp) }
        end { $0.card.id == id }
    }

    private func index(of id: RequestID) -> Int? { open.firstIndex { $0.card.id == id } }

    private func publish() {
        beginFront()
        let cards = open.map(\.card)
        watchers.values.forEach { $0.yield(cards) }
    }

    private func forget(watcher id: Int) { watchers[id] = nil }
}
