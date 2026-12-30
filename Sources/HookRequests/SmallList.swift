import Foundation

/// What a hook sends is wrapped in a binary property list of a dozen objects. Lists within lists end the whole app when they are read, some hundred
/// levels deep, so the list is looked at before: https://opensource.apple.com/source/CF/ (CFBinaryPList.c) has the form.
enum SmallList {
    /// A body, and a name and a value for each label: the hook has 13.
    static let mostObjects = 64
    private static let head = Data("bplist00".utf8), tail = 32, countAt = 8, topAt = 16

    static func isOne(_ data: Data) -> Bool {
        guard data.count >= head.count + tail, data.starts(with: head) else { return false }
        let tail = data.suffix(tail)
        return number(at: countAt, in: tail) <= mostObjects && number(at: topAt, in: tail) <= mostObjects
    }

    private static func number(at place: Int, in tail: Data) -> UInt64 { tail.dropFirst(place).prefix(8).reduce(0) { $0 << 8 | UInt64($1) } }
}
