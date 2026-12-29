import Foundation

/// One message between the hub and its helper on a server, as `helper/src/frame.rs` has it: length, kind, id, payload.
struct RemoteFrame: Equatable {
    enum Kind: UInt8 {
        case hello = 0x48 // H
        case request = 0x52 // R
        /// The asker has left.
        case left = 0x43 // C
        /// The answer was written whole.
        case delivered = 0x44 // D
        /// There is nobody with that id to answer.
        case notOpen = 0x47 // G
        case sessions = 0x53 // S
        /// Those of an agent that has them in files its processes hold open.
        case heldSessions = 0x58 // X
        /// A turn of Claude has ended by an error. It is about no request, and nobody waits.
        case stopped = 0x45 // E
        /// Another helper has taken the place of this one.
        case takenOver = 0x54 // T
        case alive = 0x50 // P
        case answer = 0x41 // A
        case letGo = 0x4C // L
    }

    /// The helper's own id of a request: 16 bytes, made once. All zeros where a message is about no request.
    typealias ID = Data

    static let idSize = 16
    static let nobody = ID(count: idSize)
    /// Kind and id.
    static let headSize = 1 + idSize
    /// All that comes after the length.
    static let most = 1_048_576 + 65_536

    let kind: Kind
    var id = nobody
    var payload = Data()

    /// `nil` when the payload has no room.
    var bytes: Data? {
        let size = Self.headSize + payload.count
        guard size <= Self.most else { return nil }
        return Data(stride(from: 24, through: 0, by: -8).map { UInt8(truncatingIfNeeded: size >> $0) } + [kind.rawValue]) + id + payload
    }
}

/// Puts messages together from the pieces that a line gives out.
struct RemoteFrameParser {
    /// What nobody who keeps to the rules sends. Nothing after it can be read.
    struct Fault: Error {}

    private var buffer = Data()
    /// What of `buffer` has been read. Many small messages come in one piece, and moving the rest up after each would take ever longer.
    private var read = 0

    mutating func append(_ piece: Data) {
        buffer.removeFirst(read)
        read = 0
        buffer.append(piece)
    }

    /// `nil` until a message is whole. A wrong length or kind fails at once, before the payload is taken in.
    mutating func next() throws(Fault) -> RemoteFrame? {
        var rest = buffer.dropFirst(read)
        guard let length = rest.takeNumber(UInt32.self) else { return nil }
        guard (RemoteFrame.headSize...RemoteFrame.most).contains(Int(length)) else { throw Fault() }
        guard let first = rest.first else { return nil }
        guard let kind = RemoteFrame.Kind(rawValue: first) else { throw Fault() }
        guard let whole = rest.take(Int(length)) else { return nil }
        read = buffer.count - rest.count
        return RemoteFrame(kind: kind, id: Data(whole.dropFirst().prefix(RemoteFrame.idSize)), payload: Data(whole.dropFirst(RemoteFrame.headSize)))
    }
}

extension Data {
    /// The next bytes, taken off. `nil`, and nothing taken, when there are fewer.
    mutating func take(_ size: Int) -> Data? {
        guard count >= size else { return nil }
        defer { self = dropFirst(size) }
        return prefix(size)
    }

    /// A number with its highest byte first.
    mutating func takeNumber<Number: FixedWidthInteger>(_: Number.Type) -> Number? {
        take(MemoryLayout<Number>.size)?.reduce(0) { $0 << 8 | Number($1) }
    }
}
