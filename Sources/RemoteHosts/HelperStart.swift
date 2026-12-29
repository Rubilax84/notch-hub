import Foundation

/// Finds where the helper begins to speak. Before it the server's shell may greet whoever comes, and `RemoteCommand.bridge` prints a line
/// that says which helper follows.
struct HelperStart {
    /// The number of the helper that comes with this hub: `NUMBER` in `helper/src/main.rs`.
    static let newest = 2
    /// Longer than any greeting.
    static let most = 65_536
    private static let mark = Data("\nnotch-hub:helper=".utf8), end = UInt8(ascii: "\n")

    private var heard = Data()
    /// So much was said, and no helper has begun.
    var isTooLong: Bool { heard.count > Self.most }

    /// The number of the helper, 0 for one that has none yet, and what it has said already. `nil` until it begins.
    mutating func take(_ piece: Data) -> (number: Int, rest: Data)? {
        heard += piece
        guard let mark = heard.range(of: Self.mark), let end = heard[mark.upperBound...].firstIndex(of: Self.end) else { return nil }
        return (Int(String(decoding: heard[mark.upperBound..<end], as: UTF8.self)) ?? 0, Data(heard[(end + 1)...]))
    }
}
