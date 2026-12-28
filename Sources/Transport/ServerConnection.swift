import Foundation

/// Takes one request, acknowledges it and watches the client until it is answered or leaves.
/// All state is confined to `queue`.
final class ServerConnection: Connection, @unchecked Sendable {
    private enum Stage { case reading, waiting, over }

    let id = UUID()
    /// Asked once, while the client is there: later there would be nobody to ask.
    private(set) var signer: CodeSigner?
    private let socket: Socket
    private let queue: DispatchQueue
    private let source: any DispatchSourceRead
    private let asksSigner: Bool
    private let onEvent: (ServerEvent) -> Void
    private var stage = Stage.reading
    private var parser = FrameParser()

    /// `onEvent` runs on `queue`. It gets `closed` even when nothing was received.
    init(_ socket: Socket, queue: DispatchQueue, asksSigner: Bool = false, onEvent: @escaping (ServerEvent) -> Void) {
        self.socket = socket
        self.queue = queue
        self.asksSigner = asksSigner
        self.onEvent = onEvent
        source = DispatchSource.makeReadSource(fileDescriptor: socket.descriptor, queue: queue)
        source.setCancelHandler { socket.close() }
        source.setEventHandler { [weak self] in self?.read() }
    }

    /// A client that has not sent its request in time is let go, so that it does not hold a place.
    func start(requestLimit: DispatchTimeInterval) {
        source.activate()
        queue.asyncAfter(deadline: .now() + requestLimit) { [weak self] in
            guard let self, stage == .reading else { return }
            finish()
        }
    }

    func reply(_ payload: Data) async -> WriteOutcome {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: self.write(payload)) }
        }
    }

    func close() {
        queue.async { self.finish() }
    }

    /// Only on `queue`.
    func finish() {
        guard stage != .over else { return }
        stage = .over
        source.cancel()
        onEvent(.closed(id))
    }

    private func write(_ payload: Data) -> WriteOutcome {
        guard stage == .waiting else { return .nothing }
        defer { finish() }
        guard let bytes = try? Frame(.reply, payload).bytes, let count = socket.write(bytes), count > 0 else { return .nothing }
        return count == bytes.count ? .complete : .partial
    }

    private func read() {
        switch (socket.read(), stage) {
        case (.nothingYet, _), (_, .over): break
        case (.bytes(let piece), .reading):
            parser.append(piece)
            takeRequest()
        // A client that waits has nothing more to say.
        case (.bytes, .waiting), (.ended, _): finish()
        }
    }

    private func takeRequest() {
        do {
            guard let frame = try parser.next() else { return }
            guard frame.kind == .request, parser.isEmpty else { return finish() }
            let acknowledgement = try Frame(.acknowledgement).bytes
            guard socket.write(acknowledgement) == acknowledgement.count else { return finish() }
            if asksSigner { signer = CodeSigner(at: socket) }
            stage = .waiting
            onEvent(.received(self, frame.payload))
        } catch {
            finish()
        }
    }
}
