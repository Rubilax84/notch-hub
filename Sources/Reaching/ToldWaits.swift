import CryptoKit
import Foundation

/// The waits that were told of, so that none is told of twice: not after a new start of the app, and not when a server is back whose connection was
/// lost. Of each session the last one, by when it began.
struct ToldWaits: Equatable {
    /// In seconds. The clock of a server is read anew with each connection, so the same moment is a little other then. Nobody is told of before half a
    /// minute is over, so another wait of the same session has not begun as soon.
    static let wobble = 10.0
    /// More are not kept. Those go first that began first.
    static let most = 200

    /// What is kept on disk: no name can be read from it.
    private(set) var kept: [String: Double]

    init(_ kept: [String: Double] = [:]) { self.kept = kept }

    static func isSame(_ one: Double, _ other: Double) -> Bool { abs(one - other) < wobble }

    func has(_ about: String, began: Double) -> Bool { kept[Self.mark(about)].map { Self.isSame($0, began) } ?? false }

    mutating func add(_ about: String, began: Double) {
        kept[Self.mark(about)] = began
        if kept.count > Self.most, let first = kept.min(by: { $0.value < $1.value })?.key { kept[first] = nil }
    }

    private static func mark(_ about: String) -> String { SHA256.hash(data: Data(about.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined() }
}
