import Foundation
import KeepAwake

/// The Mac's power as a test says it is.
public final class FakePower: PowerSource, @unchecked Sendable { // behind the lock
    private let lock = NSLock()
    private var state: PowerState?
    private var listeners: [UUID: AsyncStream<PowerState>.Continuation] = [:]

    /// `nil`: it has not told yet.
    public init(_ state: PowerState? = PowerState(isOnMains: true, charge: 80)) { self.state = state }

    public var listening: Int { lock.withLock { listeners.count } }

    public func states() -> AsyncStream<PowerState> {
        AsyncStream { continuation in
            let id = UUID()
            let now = lock.withLock { () -> PowerState? in
                listeners[id] = continuation
                return state
            }
            if let now { continuation.yield(now) }
            continuation.onTermination = { [weak self] _ in self?.lock.withLock { self?.listeners[id] = nil } }
        }
    }

    public func say(onMains isOnMains: Bool, _ charge: Int?) {
        let next = PowerState(isOnMains: isOnMains, charge: charge)
        lock.withLock { () -> [AsyncStream<PowerState>.Continuation] in
            state = next
            return Array(listeners.values)
        }.forEach { $0.yield(next) }
    }

    public func finish() { lock.withLock { Array(listeners.values) }.forEach { $0.finish() } }
}

/// Work as a test says it is. What works is a printer: nobody but the app knows of agents.
@MainActor
public final class FakeWork: WorkSource {
    public let words: WorkWords
    private let told: AsyncStream<Bool?>
    private let tell: AsyncStream<Bool?>.Continuation

    public init(
        _ isAtWork: Bool? = false,
        words: WorkWords = WorkWords(choice: "While Printers Print", presence: "a printer prints", absence: "No printer prints", silence: "Needs a printer")
    ) {
        self.words = words
        (told, tell) = AsyncStream.makeStream()
        tell.yield(isAtWork)
    }

    public func say(_ isAtWork: Bool?) { tell.yield(isAtWork) }
    public func finish() { tell.finish() }

    public func follow(_ tell: @escaping @MainActor (Bool?) -> Void) async {
        for await isAtWork in told { tell(isAtWork) }
    }
}

/// Counts what stands in the way of sleep, and touches no Mac.
@MainActor
public final class FakeBlocker: @MainActor SleepBlocker {
    /// The reasons of all that is in force now, and of all there ever were.
    public private(set) var standing: [String] = [], asked: [String] = []
    /// There was a moment without any since the first.
    public private(set) var hadGap = false
    public var refuses = false

    public init() {}

    public func block(_ reason: String) -> (any SleepBlock)? {
        asked.append(reason)
        guard !refuses else { return nil }
        standing.append(reason)
        return Block { [weak self] in
            guard let self else { return }
            standing.remove(at: standing.firstIndex(of: reason)!)
            if standing.isEmpty { hadGap = true }
        }
    }

    private final class Block: SleepBlock {
        private let end: @MainActor () -> Void
        init(end: @escaping @MainActor () -> Void) { self.end = end }
        deinit { MainActor.assumeIsolated { [end] in end() } }
    }
}
