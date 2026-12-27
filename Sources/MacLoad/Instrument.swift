import Darwin
import LoadCore

/// Tells one or a few figures of a sample. One that the Mac does not have is left out, and its figures stay missing.
protocol Instrument {
    /// `time` is `awakeTime()`.
    mutating func read(into sample: inout LoadSample, at time: Double)
}

/// Seconds since the Mac was started, without those it slept. The counters of the system stand still then as well.
func awakeTime() -> Double { Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1e9 }

/// A change between two samples that lie further apart is no figure of this moment.
let longestInterval = 5.0

/// A private library of macOS. After an update a function may be gone: then only the figure that needs it goes.
struct PrivateLibrary {
    struct Missing: Error { let name: String }

    private let handle: UnsafeMutableRawPointer

    init(_ path: String) throws {
        guard let handle = dlopen(path, RTLD_LAZY) else { throw Missing(name: path) }
        self.handle = handle
    }

    /// Its type is the one of the place it is put into. Nothing checks it: it has to be right.
    func function<F>(_ name: String) throws -> F {
        guard let function = dlsym(handle, name) else { throw Missing(name: name) }
        return unsafeBitCast(function, to: F.self)
    }
}
