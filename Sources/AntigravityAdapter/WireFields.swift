import Foundation

/// The fields of a message as Protocol Buffers write it, without its description: only what stands at a number that we know is asked for.
/// It may hold anything: what is no such message has no fields from there on.
struct WireFields {
    private let bytes: Data

    init(_ bytes: Data) { self.bytes = bytes }

    func number(_ field: UInt64) -> UInt64? {
        for case (field, .number(let number)) in Walk(rest: bytes) { return number }
        return nil
    }

    func message(_ field: UInt64) -> WireFields? {
        for case (field, .bytes(let bytes)) in Walk(rest: bytes) { return WireFields(bytes) }
        return nil
    }

    private enum Value { case number(UInt64), bytes(Data), other }

    private struct Walk: Sequence, IteratorProtocol {
        var rest: Data

        mutating func next() -> (UInt64, Value)? {
            guard let key = varint() else { return nil }
            switch key & 7 {
            case 0: return varint().map { (key >> 3, .number($0)) }
            case 1: return take(8).map { _ in (key >> 3, .other) }
            case 2: return varint().flatMap { take($0) }.map { (key >> 3, .bytes($0)) }
            case 5: return take(4).map { _ in (key >> 3, .other) }
            default: return nil
            }
        }

        private mutating func take(_ count: UInt64) -> Data? {
            guard count <= UInt64(rest.count) else { return nil }
            defer { rest = rest.dropFirst(Int(count)) }
            return rest.prefix(Int(count))
        }

        private mutating func varint() -> UInt64? {
            var number: UInt64 = 0
            for place in 0..<10 {
                guard let byte = rest.popFirst() else { return nil }
                number |= UInt64(byte & 0x7F) << (7 * UInt64(place))
                if byte < 0x80 { return number }
            }
            return nil
        }
    }
}
