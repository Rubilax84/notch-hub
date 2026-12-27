import Darwin
import Foundation

/// Asks the listening app one thing and waits for the answer.
public struct SocketClient: Sendable {
    public struct Limits: Sendable {
        public var acknowledgement: Duration
        /// Longer than a card stands in the app, so that the app is the one to end a request.
        public var reply: Duration

        public init(acknowledgement: Duration = .milliseconds(300), reply: Duration = .seconds(70)) {
            self.acknowledgement = acknowledgement
            self.reply = reply
        }
    }

    public enum Failure: Error, Equatable { case notListening, untrusted, late, hungUp, unexpected }

    private let folder: SocketFolder
    private let requirement: CodeRequirement
    private let limits: Limits
    private let clock = ContinuousClock()

    public init(in folder: SocketFolder, trusting requirement: CodeRequirement, limits: Limits = Limits()) {
        self.folder = folder
        self.requirement = requirement
        self.limits = limits
    }

    /// Nothing of `request` leaves this process before the listener has proven to be the app.
    public func ask(_ request: Data) throws -> Data {
        let bytes = try Frame(.request, request).bytes
        guard let socket = try? Socket.connect(to: folder.socketPath) else { throw Failure.notListening }
        defer { socket.close() }
        guard requirement.isMet(by: socket) else { throw Failure.untrusted }

        var parser = FrameParser()
        let acknowledgedBy = clock.now + limits.acknowledgement
        try write(bytes, to: socket, by: acknowledgedBy)
        guard try read(&parser, from: socket, by: acknowledgedBy).kind == .acknowledgement else { throw Failure.unexpected }
        let reply = try read(&parser, from: socket, by: clock.now + limits.reply)
        guard reply.kind == .reply else { throw Failure.unexpected }
        return reply.payload
    }

    private func write(_ bytes: Data, to socket: Socket, by deadline: ContinuousClock.Instant) throws {
        var rest = bytes[...]
        while !rest.isEmpty {
            try wait(for: POLLOUT, on: socket, until: deadline)
            guard let count = socket.write(rest) else { throw Failure.hungUp }
            rest = rest.dropFirst(count)
        }
    }

    private func read(_ parser: inout FrameParser, from socket: Socket, by deadline: ContinuousClock.Instant) throws -> Frame {
        while true {
            if let frame = try parser.next() { return frame }
            try wait(for: POLLIN, on: socket, until: deadline)
            switch socket.read() {
            case .bytes(let piece): parser.append(piece)
            case .nothingYet: break
            case .ended: throw Failure.hungUp
            }
        }
    }

    /// Sleeps in the kernel until the socket is ready.
    private func wait(for event: Int32, on socket: Socket, until deadline: ContinuousClock.Instant) throws {
        let left = (deadline - clock.now) / .milliseconds(1)
        guard left > 0 else { throw Failure.late }
        var entry = pollfd(fd: socket.descriptor, events: Int16(event), revents: 0)
        // An interruption or the end of the time: the caller comes back, and the check above decides.
        _ = poll(&entry, 1, Int32(left.rounded(.up)))
    }
}
