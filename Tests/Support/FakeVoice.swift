import Announcing
import Speech
import Synchronization

/// Somebody who can speak and makes no sound.
@MainActor
public final class FakeVoice: Speaking {
    /// The sentences that were made, begun to be said, and said to their end.
    public private(set) var made: [String] = [], begun: [String] = [], said: [String] = []
    public private(set) var resets = 0
    /// It was asked for two things at once.
    public private(set) var hasClashed = false
    public var failsToMake: SpeechFailure?, failsToPlay: SpeechFailure?
    /// Makes, or plays, until `goOn` or a cancellation.
    public var holdsMaking = false, holdsPlaying = false
    public var isHeld: Bool { held.withLock { $0 != nil } }

    private let held = Mutex<CheckedContinuation<Void, Never>?>(nil)
    private var isBusy = false
    private var ready: (Prepared, String)?

    public init() {}

    public func prepare(_ text: String) async throws(SpeechFailure) -> Prepared {
        try begin()
        defer { isBusy = false }
        made.append(text)
        if holdsMaking { await hold() }
        guard !Task.isCancelled else { throw .cancelled }
        if let failsToMake { throw failsToMake }
        let prepared = Prepared(length: .seconds(2))
        ready = (prepared, text)
        return prepared
    }

    public func play(_ prepared: Prepared) async throws(SpeechFailure) {
        try begin()
        defer { isBusy = false }
        guard let (known, text) = ready, known == prepared else { throw .gone }
        ready = nil
        begun.append(text)
        if holdsPlaying { await hold() }
        guard !Task.isCancelled else { throw .cancelled }
        if let failsToPlay { throw failsToPlay }
        said.append(text)
    }

    public func reset() async {
        resets += 1
        goOn()
    }

    public nonisolated func goOn() {
        let waiting = held.withLock { held in
            defer { held = nil }
            return held
        }
        waiting?.resume()
    }

    private func begin() throws(SpeechFailure) {
        guard !isBusy else {
            hasClashed = true
            throw .busy
        }
        isBusy = true
    }

    private func hold() async {
        await withTaskCancellationHandler {
            await withCheckedContinuation { waiting in
                held.withLock { $0 = waiting }
                if Task.isCancelled { goOn() } // just before
            }
        } onCancel: { goOn() }
    }
}

/// A Mac that is as quiet as the test says.
@MainActor
public final class FakeRoom: QuietSource {
    public var reasons: Set<Quiet.Reason> = []
    /// How often it was asked.
    public private(set) var asked = 0
    /// Called each time it is asked, with how often that was.
    public var onAsked: (Int) -> Void = { _ in }

    public init() {}

    public func quiet() async -> Quiet {
        asked += 1
        onAsked(asked)
        await Task.yield()
        return Quiet(reasons)
    }

    public func isInCall() async -> Bool { await quiet().reasons.contains(.call) }
}
