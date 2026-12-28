import Darwin
import Dispatch
import Foundation

/// Calls back at each write into one of the watched files. `FolderWatcher` hears of a write only when the file is closed,
/// and what a running app writes into may stay open for days. Used on `queue` only.
public final class FileWatcher {
    private let queue: DispatchQueue
    private let onChange: () -> Void
    private var sources: [URL: any DispatchSourceFileSystemObject] = [:]

    public init(queue: DispatchQueue, onChange: @escaping () -> Void) {
        self.queue = queue
        self.onChange = onChange
    }

    deinit { sources.values.forEach { $0.cancel() } }

    /// These files and no others. One that is not there is tried again the next time.
    public func watch(_ files: Set<URL>) {
        for gone in Set(sources.keys).subtracting(files) { forget(gone) }
        for file in files where sources[file] == nil {
            let descriptor = open(file.path(percentEncoded: false), O_EVTONLY | O_CLOEXEC | O_NOFOLLOW)
            guard descriptor >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: [.write, .extend, .delete, .rename], queue: queue)
            source.setEventHandler { [weak self, unowned source] in
                // Another file may stand in its place by now.
                if !source.data.isDisjoint(with: [.delete, .rename]) { self?.forget(file) }
                self?.onChange()
            }
            source.setCancelHandler { close(descriptor) }
            source.activate()
            sources[file] = source
        }
    }

    private func forget(_ file: URL) { sources.removeValue(forKey: file)?.cancel() }
}
