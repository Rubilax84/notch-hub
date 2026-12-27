import Core
import Dispatch

/// Reads a folder again whenever asked, unless reading keeps failing: then it waits longer each time.
/// It holds no timer. Whoever asks too early is told when to ask again.
struct PacedReader {
    static let firstPause = 0.25
    static let longestPause = 8.0

    private let reader: SessionFolderReader
    private var pause = 0.0
    private var readyAt: DispatchTime?
    private(set) var reading = FolderReading()

    init(_ reader: SessionFolderReader) { self.reader = reader }

    /// Returns when to come back if it is too early, and leaves the last reading as it is.
    mutating func read(at now: DispatchTime) -> DispatchTime? {
        if let readyAt, now < readyAt { return readyAt }
        reading = reader.read(previous: reading.sessions)
        pause = reading.isFailing ? min(max(pause * 2, Self.firstPause), Self.longestPause) : 0
        readyAt = reading.isFailing ? now + pause : nil
        return nil
    }
}
