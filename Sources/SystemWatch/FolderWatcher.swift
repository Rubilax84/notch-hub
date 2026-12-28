import CoreServices
import Foundation

/// Calls back when a file in one of the folders is created, changed or removed.
public final class FolderWatcher {
    private final class Callback {
        let run: () -> Void
        init(_ run: @escaping () -> Void) { self.run = run }
    }

    private let stream: FSEventStreamRef

    /// `onChange` runs on `queue`. Returns `nil` when the system refuses the stream.
    public init?(folders: [URL], queue: DispatchQueue, onChange: @escaping () -> Void) {
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passRetained(Callback(onChange)).toOpaque(),
            retain: nil,
            release: { info in info.map { Unmanaged<Callback>.fromOpaque($0).release() } },
            copyDescription: nil
        )
        let created = FSEventStreamCreate(
            nil,
            { _, info, _, _, _, _ in info.map { Unmanaged<Callback>.fromOpaque($0).takeUnretainedValue().run() } },
            &context,
            folders.map { $0.path(percentEncoded: false) } as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.15,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer)
        )
        guard let created else { return nil }
        stream = created
        FSEventStreamSetDispatchQueue(created, queue)
        FSEventStreamStart(created)
    }

    deinit {
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
