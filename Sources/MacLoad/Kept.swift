import Synchronization

/// Something that takes long to find and stays the same: found when it is first needed, and again only when it is of no use any more.
/// That there is none is not kept: soon after the start of the Mac it may only not be there yet.
final class Kept<Value: Sendable>: Sendable {
    private let find: @Sendable () -> Value?
    private let value = Mutex<Value?>(nil)

    init(find: @escaping @Sendable () -> Value?) { self.find = find }

    /// `make` returns `nil` when it can do nothing with the value.
    func use<Result>(_ make: (Value) -> Result?) -> Result? {
        if let kept = value.withLock({ $0 }), let result = make(kept) { return result }
        let found = find()
        value.withLock { $0 = found }
        return found.flatMap(make)
    }
}
