import Core
import Dispatch
import SystemWatch

/// Reads a folder again whenever asked, unless reading keeps failing: then it waits longer each time.
/// It holds no timer. Whoever asks too early is told when to ask again.
struct PacedReader {
    private let reader: SessionFolderReader
    private var pause = GrowingPause()
    private var readyAt: DispatchTime?
    private(set) var reading = FolderReading()

    init(_ reader: SessionFolderReader) { self.reader = reader }

    /// Returns when to come back if it is too early, and leaves the last reading as it is.
    mutating func read(at now: DispatchTime) -> DispatchTime? {
        if let readyAt, now < readyAt { return readyAt }
        reading = reader.read(previous: reading.sessions)
        readyAt = pause.after(isFailing: reading.isFailing).map { now + $0 }
        return nil
    }
}
