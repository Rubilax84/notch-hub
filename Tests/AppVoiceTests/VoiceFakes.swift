import Announcing
import Foundation
@testable import NotchHub
import TestSupport
import VoiceModel

/// The file of the voice, which is there or not as a test says.
actor FakeKeeper: ModelKeeping {
    private(set) var state: ModelState
    /// What a `fetch` ends with, once it is let go on.
    private var result: ModelState
    private(set) var fetches = 0, removals = 0, checks = 0, cancellations = 0
    private var watchers: [AsyncStream<ModelState>.Continuation] = []
    /// Whether anybody has ever asked.
    var isWatched: Bool { !watchers.isEmpty }

    init(_ state: ModelState, fetched: ModelState = .ready) { (self.state, result) = (state, fetched) }

    func states() -> AsyncStream<ModelState> {
        let (states, watcher) = AsyncStream.makeStream(of: ModelState.self)
        watchers.append(watcher)
        watcher.yield(state)
        return states
    }

    func fetch() {
        fetches += 1
        set(.fetching(percent: 0))
    }

    func cancel() {
        cancellations += 1
        set(.absent(canFetch: true))
    }

    func remove() {
        removals += 1
        set(.absent(canFetch: true))
    }

    func check() {
        checks += 1
        if result != .ready { set(result) }
    }

    func set(_ state: ModelState) {
        self.state = state
        watchers.forEach { $0.yield(state) }
    }
}

@MainActor
final class FakeMac: MacWatching {
    var reasons: Set<Quiet.Reason> = []
    private(set) var asked = 0
    private(set) var onBegin: (@MainActor @Sendable () -> Void)?

    func start(onBegin: @escaping @MainActor @Sendable () -> Void) { self.onBegin = onBegin }
    func stop() { onBegin = nil }
    func quiet() async -> Quiet {
        asked += 1
        await Task.yield()
        return Quiet(reasons)
    }
    func isInCall() async -> Bool { await quiet().reasons.contains(.call) }
}

extension Announcer.Time {
    @MainActor init(_ clock: TestClock) { self.init(now: { clock.now }, sleep: { try? await clock.sleep(until: $0, tolerance: nil) }) }
}
