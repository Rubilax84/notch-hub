import Synchronization

/// Carries what hooks say of a turn, wherever they run, to whoever has the sessions at the time. While there is nobody it is dropped:
/// what ends then is not told of at all.
public final class TurnWords<Word: Sendable>: Sendable {
    private let reader = Mutex<AsyncStream<Word>.Continuation?>(nil)

    public init() {}

    public func tell(_ word: Word) { reader.withLock { $0 }?.yield(word) }

    /// For one reader at a time: a later one takes the place of an earlier.
    public func stream() -> AsyncStream<Word> {
        let (stream, next) = AsyncStream.makeStream(of: Word.self, bufferingPolicy: .bufferingNewest(64))
        let last = reader.withLock { reader in
            defer { reader = next }
            return reader
        }
        last?.finish()
        return stream
    }
}

public typealias TurnStops = TurnWords<TurnStop>
public typealias TurnQuestions = TurnWords<NextStep>
