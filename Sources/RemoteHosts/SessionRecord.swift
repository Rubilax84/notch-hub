import Foundation

/// A file in which an agent on a server keeps what a session of it is doing, and what the server says of its process.
public struct SessionRecord: Equatable, Sendable {
    public let processID: Int32
    /// It was started to print one answer and end.
    public let isPrinting: Bool
    /// When the process was started, as that system counts: Linux in ticks since it was started itself, a Mac in seconds since 1970.
    public let start: UInt64
    public let contents: Data

    public init(processID: Int32, isPrinting: Bool, start: UInt64, contents: Data) {
        self.processID = processID
        self.isPrinting = isPrinting
        self.start = start
        self.contents = contents
    }
}

/// All the sessions on a server, as they were told at one moment.
public struct SessionList: Equatable, Sendable {
    public let records: [SessionRecord]
    /// By how many seconds the clock of this Mac is ahead of that of the server, with the way of the message.
    public let lag: Double

    public init(_ records: [SessionRecord], lag: Double = 0) {
        self.records = records
        self.lag = lag
    }

    /// The server's time in milliseconds since 1970, and the sessions. `now` is the time here. `nil` when it is not to the last byte what the helper sends.
    init?(reading payload: Data, at now: Date) {
        var rest = payload
        guard let lag = rest.takeLag(at: now), let records = [SessionRecord](reading: rest) else { return nil }
        self.init(records, lag: lag)
    }
}

extension Data {
    /// The time at which a list was told, taken off: by how many seconds `now` is ahead of it.
    mutating func takeLag(at now: Date) -> Double? {
        // Whatever the time is, a sum of such numbers cannot fail.
        takeNumber(UInt64.self).map { now.timeIntervalSince1970 - Double($0) / 1000 }
    }
}

extension [SessionRecord] {
    private static let most = 200

    init?(reading payload: Data) {
        var rest = payload, records: [SessionRecord] = []
        while !rest.isEmpty {
            guard records.count < Self.most, let id = rest.takeNumber(UInt32.self).flatMap(Int32.init(exactly:)), let flags = rest.takeNumber(UInt8.self),
                  let start = rest.takeNumber(UInt64.self), let size = rest.takeNumber(UInt32.self), let contents = rest.take(Int(size))
            else { return nil }
            records.append(SessionRecord(processID: id, isPrinting: flags & 1 == 1, start: start, contents: Data(contents)))
        }
        self = records
    }
}
