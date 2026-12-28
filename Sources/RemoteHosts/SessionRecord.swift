import Foundation

/// A file in which an agent on a server keeps what a session of it is doing, and what the server says of its process.
public struct SessionRecord: Equatable, Sendable {
    public let processID: Int32
    /// It was started to print one answer and end.
    public let isPrinting: Bool
    /// When the process was started, in ticks since the server was.
    public let start: UInt64
    public let contents: Data

    public init(processID: Int32, isPrinting: Bool, start: UInt64, contents: Data) {
        self.processID = processID
        self.isPrinting = isPrinting
        self.start = start
        self.contents = contents
    }
}

extension [SessionRecord] {
    private static let most = 200

    /// `nil` when it is not to the last byte what the helper sends.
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
