import Darwin

/// The work that something takes, in instructions of the processor. Unlike its time that is the same on a busy Mac, and on a slow core of it.
public enum Effort {
    /// `nil` when this Mac does not count them. `work` has to stay on its thread, which alone is counted.
    public static func instructions(in work: () -> Void) -> UInt64? {
        guard let before = count() else { return nil }
        work()
        return count().map { $0 - before }
    }

    /// The system's own function for it has no public name.
    private static let counts = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "thread_selfcounts").map {
        unsafeBitCast($0, to: (@convention(c) (UInt32, UnsafeMutableRawPointer, Int) -> Int32).self)
    }

    private static func count() -> UInt64? {
        var told: (instructions: UInt64, cycles: UInt64) = (0, 0)
        let isTold = withUnsafeMutableBytes(of: &told) { counts?(1, $0.baseAddress!, $0.count) == 0 }
        return isTold && told.instructions > 0 ? told.instructions : nil
    }
}
