import Foundation

/// What can be told of a JSON text before it is read, without going into it: the time grows with its length, the stack not at all.
struct JSONOutline {
    /// Deeper than this nobody reads, and some 170 levels are more than the small stack of a shared thread can take: the app would end.
    static let deepest = 32

    /// How many names it has: behind each there is a colon, and no other stands outside a string.
    private(set) var names = 0
    /// How many lists and objects stand inside each other at the deepest place.
    private(set) var depth = 0
    var isShallow: Bool { depth <= Self.deepest }

    /// `nil` for another encoding than UTF-8: only that has no zero bytes.
    init?(_ json: Data) {
        var isInString = false, isEscaped = false, level = 0
        for byte in json {
            switch byte {
            case 0: return nil
            case _ where isEscaped: isEscaped = false
            case UInt8(ascii: "\\"): isEscaped = isInString
            case UInt8(ascii: "\""): isInString.toggle()
            case _ where isInString: break
            case UInt8(ascii: ":"): names += 1
            case UInt8(ascii: "["), UInt8(ascii: "{"):
                level += 1
                depth = max(depth, level)
            case UInt8(ascii: "]"), UInt8(ascii: "}"): level -= 1
            default: break
            }
        }
    }
}
