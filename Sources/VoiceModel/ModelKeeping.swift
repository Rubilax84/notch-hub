/// Has the model the voice speaks with, or can get it. Nothing is fetched, and no file is read, before somebody asks.
public protocol ModelKeeping: Sendable {
    /// What is so now, and each change after that.
    func states() async -> AsyncStream<ModelState>
    /// Gets it, unless it is there or on its way, and comes back when that is over, one way or the other.
    func fetch() async
    /// Breaks off a `fetch`. Nothing is left of it.
    func cancel() async
    /// Takes the model away, and breaks off a `fetch`.
    func remove() async
    /// Reads the whole file once more: for when whoever speaks with it says that it is damaged.
    func check() async
}

public enum ModelState: Equatable, Sendable {
    /// `canFetch` is not so where the app knows no place to get it from.
    case absent(canFetch: Bool)
    case fetching(percent: Int)
    case ready
    case broken(ModelFault)
}

public enum ModelFault: Error, Equatable, Sendable {
    /// The place could not be reached, or has no such file.
    case unreachable
    /// What came, or what lies here, is not the file it should be.
    case damaged
    /// It could not be written: the disk may be full.
    case disk
}
