import Foundation
import LoadCore
@testable import MacLoad
import Testing

/// This Mac as it is, to compare with another tool: LOAD_LIVE=<seconds> swift test --filter Live
@Suite(.enabled(if: ProcessInfo.processInfo.environment["LOAD_LIVE"] != nil))
struct Live {
    @Test func samples() async {
        var left = Int(ProcessInfo.processInfo.environment["LOAD_LIVE"] ?? "") ?? 5
        for await sample in MacLoadSource().samples() {
            print("MEASURE", Date.now.formatted(.iso8601.time(includingFractionalSeconds: true)), sample)
            left -= 1
            if left == 0 { break }
        }
    }

    /// Time on the processor for one sample of each instrument, at a priority as low as the source's.
    @Test func costs() async throws {
        await Task.detached(priority: .utility) {
            func used() -> Double { Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e6 }
            for index in MacLoadSource.ofThisMac().indices {
                let start = used()
                var instrument = MacLoadSource.ofThisMac()[index]
                var sample = LoadSample()
                let made = used()
                for _ in 0..<20 {
                    instrument.read(into: &sample, at: awakeTime())
                    usleep(100_000)
                }
                print("MEASURE \(type(of: instrument)): one sample \(((used() - made) / 20 * 100).rounded() / 100) ms, all made in \((made - start).rounded()) ms")
            }
        }.value
    }

    /// Three thousand samples, close to an hour of an open hub, leave nothing behind.
    @Test func keepsNoMemory() async throws {
        func footprint() -> Int {
            var info = rusage_info_v4()
            _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0) } }
            return Int(info.ri_phys_footprint >> 10)
        }
        var count = 0, early = 0
        for await _ in MacLoadSource(pause: .milliseconds(1), instruments: MacLoadSource.ofThisMac).samples() {
            count += 1
            if count == 500 { early = footprint() }
            if count == 3000 { break }
        }
        print("MEASURE \(early) KB after 500 samples, \(footprint()) KB after 3000")
        #expect(footprint() - early < 5000)
    }
}
