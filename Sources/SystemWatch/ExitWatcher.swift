import Dispatch

/// Calls back when one of the watched processes ends. Used on `queue` only.
public final class ExitWatcher {
    private let queue: DispatchQueue
    private let onExit: () -> Void
    private var sources: [Int32: any DispatchSourceProcess] = [:]

    public init(queue: DispatchQueue, onExit: @escaping () -> Void) {
        self.queue = queue
        self.onExit = onExit
    }

    deinit { sources.values.forEach { $0.cancel() } }

    /// These processes and no others.
    public func watch(_ processes: Set<Int32>) {
        for gone in Set(sources.keys).subtracting(processes) {
            sources.removeValue(forKey: gone)?.cancel()
        }
        for process in processes where sources[process] == nil {
            let source = DispatchSource.makeProcessSource(identifier: process, eventMask: .exit, queue: queue)
            source.setEventHandler { [weak self] in self?.onExit() }
            source.activate()
            sources[process] = source
        }
    }
}
