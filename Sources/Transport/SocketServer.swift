import Darwin
import Foundation

/// Listens in a folder for as long as it lives. All state is confined to `queue`.
public final class SocketServer: @unchecked Sendable {
    struct Limits {
        /// More clients than this are turned away at once.
        var connections = 32
        var request = DispatchTimeInterval.seconds(2)
        /// How long it takes nobody in after it could not, with no file handles left, say.
        var pause = DispatchTimeInterval.seconds(1)
    }

    /// For one reader. Ends when the server stops.
    public let events: AsyncStream<ServerEvent>

    private let limits: Limits
    private let asksSigner: Bool
    private let isAllowed: (Socket) -> Bool
    private let accept: (Socket) -> Socket.Accepted
    private let continuation: AsyncStream<ServerEvent>.Continuation
    private let queue = DispatchQueue(label: "NotchHub.SocketServer", qos: .userInitiated)
    private let source: any DispatchSourceRead
    private let listener: Socket
    /// Left once the folder is free for another server.
    private let holding = DispatchGroup()
    private var connections: [UUID: ServerConnection] = [:]
    private var received: Set<UUID> = []
    private var isStopped = false
    private var isPaused = false

    /// Fails with `SocketFolder.Failure.inUse` when another copy of the app is listening.
    /// `asksSigner`: each connection tells whose program it is.
    public convenience init(in folder: SocketFolder, asksSigner: Bool = false) throws {
        try self.init(in: folder, limits: Limits(), asksSigner: asksSigner)
    }

    init(
        in folder: SocketFolder,
        limits: Limits,
        asksSigner: Bool = false,
        isAllowed: @escaping (Socket) -> Bool = { Peer.isOwned(by: getuid(), $0) },
        accept: @escaping (Socket) -> Socket.Accepted = { $0.accept() }
    ) throws {
        try folder.prepare()
        let lock = try folder.lock()
        do {
            try folder.removeStaleSocket()
            listener = try Socket.listen(at: folder.socketPath, backlog: Int32(limits.connections))
        } catch {
            close(lock)
            throw error
        }
        self.limits = limits
        self.asksSigner = asksSigner
        self.isAllowed = isAllowed
        self.accept = accept
        (events, continuation) = AsyncStream.makeStream()
        source = DispatchSource.makeReadSource(fileDescriptor: listener.descriptor, queue: queue)
        // The lock goes last: until then nobody else may touch the socket's file.
        holding.enter()
        source.setCancelHandler { [listener, holding] in
            listener.close()
            try? folder.removeStaleSocket()
            close(lock)
            holding.leave()
        }
        source.setEventHandler { [weak self] in self?.welcome() }
        source.activate()
    }

    deinit { tearDown() }

    /// Over on return: nothing more is told of, and the folder is free. It waits for the queue, so it is not for the handler of a cancellation.
    public func stop() {
        queue.sync { tearDown() }
        holding.wait()
    }

    /// Gives each event to `take`, one after the other, until the task is cancelled. Then the server is stopped, and that is over on return.
    public func serve(_ take: (ServerEvent) async -> Void) async {
        await withTaskCancellationHandler {
            for await event in events { await take(event) }
        } onCancel: {
            // Never `stop`: the runtime holds the task meanwhile, and the queue may be about to wake that very task with what became of a reply.
            queue.async { self.tearDown() }
        }
        stop() // here nobody holds the task
    }

    private func tearDown() {
        guard !isStopped else { return }
        isStopped = true
        source.cancel()
        goOn() // a source that is paused would never end
        connections.values.forEach { $0.finish() }
        continuation.finish()
    }

    private func welcome() {
        switch accept(listener) {
        case .nobody: break
        case .failed: pause()
        case .socket(let socket):
            guard connections.count < limits.connections, isAllowed(socket) else { return socket.close() }
            let connection = ServerConnection(socket, queue: queue, asksSigner: asksSigner) { [weak self] in self?.pass($0) }
            connections[connection.id] = connection
            connection.start(requestLimit: limits.request)
        }
    }

    /// Whoever is at the door stays there, so trying again at once would keep the processor busy for nothing.
    /// Those who are in already wait and are answered as ever. Whoever has to wait too long asks without us.
    private func pause() {
        isPaused = true
        source.suspend()
        queue.asyncAfter(deadline: .now() + limits.pause) { [weak self] in self?.goOn() }
    }

    private func goOn() {
        guard isPaused else { return }
        isPaused = false
        source.resume()
    }

    private func pass(_ event: ServerEvent) {
        switch event {
        case .received(let connection, _): received.insert(connection.id)
        case .closed(let id):
            connections[id] = nil
            guard received.remove(id) != nil else { return }
        }
        continuation.yield(event)
    }
}
