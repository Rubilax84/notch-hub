import Darwin

/// What this program can never do, whatever the libraries in it or a spoiled model would have it do: reach a network, change a file, start
/// another program. macOS holds it to that until it ends.
enum Confinement {
    private static let rules = "(version 1)(allow default)(deny network*)(deny file-write*)(deny process-fork)(deny process-exec*)"

    /// To be called before anything else is loaded. `false` when macOS did not take it, and then the program must not go on.
    static func begin() -> Bool {
        // `sandbox_init` is marked as deprecated, with nothing in its place for a program that is no app. It is asked for by name, so that the
        // build says nothing of it; should it ever be gone, the voice is silent.
        typealias Begin = @convention(c) (_ rules: UnsafePointer<CChar>, _ flags: UInt64, _ complaint: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>) -> Int32
        guard let place = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "sandbox_init") else { return false }
        var complaint: UnsafeMutablePointer<CChar>?
        return unsafeBitCast(place, to: Begin.self)(rules, 0, &complaint) == 0
    }
}
