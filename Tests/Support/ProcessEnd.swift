import Foundation

extension Process {
    /// Returns when it has ended. In the place of `waitUntilExit`, which was seen on 2026-12-29 (macOS 27.3) to wait on for ever, on a thread
    /// of a queue, for a process that had long ended: about once in ten runs of a suite.
    public func waitForEnd() { while isRunning { usleep(2000) } }
}
