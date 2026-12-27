import Foundation

/// One message on the socket: version, kind, length, payload.
struct Frame: Equatable {
    enum Kind: UInt8 {
        case request = 1
        /// The request has been read whole. It has no payload.
        case acknowledgement = 2
        case reply = 3
    }

    enum Failure: Error { case tooLarge, wrongVersion, unknownKind, wrongPayload }

    static let version: UInt8 = 1
    static let headerSize = 6
    static let payloadLimit = 1_048_576

    let kind: Kind
    let payload: Data

    /// Only an acknowledgement is empty: an empty request or reply says nothing and is taken for a fault.
    init(_ kind: Kind, _ payload: Data = Data()) throws {
        guard payload.count <= Self.payloadLimit else { throw Failure.tooLarge }
        guard payload.isEmpty == (kind == .acknowledgement) else { throw Failure.wrongPayload }
        self.kind = kind
        self.payload = payload
    }

    var bytes: Data {
        let size = UInt32(payload.count)
        let header = [Self.version, kind.rawValue] + stride(from: 24, through: 0, by: -8).map { UInt8(truncatingIfNeeded: size >> UInt32($0)) }
        return Data(header) + payload
    }
}

/// Puts frames together from the pieces a socket gives out.
struct FrameParser {
    private var buffer = Data()

    var isEmpty: Bool { buffer.isEmpty }

    mutating func append(_ piece: Data) { buffer.append(piece) }

    /// `nil` until a frame is whole. A bad header fails at once, before its payload is taken in.
    mutating func next() throws -> Frame? {
        guard buffer.count >= Frame.headerSize else { return nil }
        let header = [UInt8](buffer.prefix(Frame.headerSize))
        guard header[0] == Frame.version else { throw Frame.Failure.wrongVersion }
        guard let kind = Frame.Kind(rawValue: header[1]) else { throw Frame.Failure.unknownKind }
        let size = header[2...].reduce(0) { $0 << 8 | Int($1) }
        guard size <= Frame.payloadLimit else { throw Frame.Failure.tooLarge }
        guard buffer.count >= Frame.headerSize + size else { return nil }
        let frame = try Frame(kind, Data(buffer.dropFirst(Frame.headerSize).prefix(size)))
        buffer = Data(buffer.dropFirst(Frame.headerSize + size))
        return frame
    }
}
