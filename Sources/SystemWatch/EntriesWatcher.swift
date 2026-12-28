import Darwin
import Dispatch
import Foundation

/// Calls back when something is put into a folder, taken out of it or renamed in it.
/// What goes on deeper, or inside a file, does not wake it: the system tells only of the folder's own list.
public final class EntriesWatcher {
    private let source: any DispatchSourceFileSystemObject

    /// `onChange` runs on `queue`. Returns `nil` when the folder cannot be opened.
    public init?(folder: URL, queue: DispatchQueue, onChange: @escaping () -> Void) {
        let descriptor = open(folder.path(percentEncoded: false), O_EVTONLY | O_CLOEXEC)
        guard descriptor >= 0 else { return nil }
        source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: queue)
        source.setEventHandler(handler: onChange)
        source.setCancelHandler { close(descriptor) }
        source.activate()
    }

    deinit { source.cancel() }
}
