import Foundation

/// How one voice speaks: a row of numbers for each length of a text, in tokens.
struct VoiceStyle {
    static let width = 256

    private let rows: [Float]

    /// `nil` when it is not a table of them.
    init?(_ data: Data) {
        guard !data.isEmpty, data.count % (Self.width * MemoryLayout<Float>.size) == 0 else { return nil }
        rows = data.withUnsafeBytes { bytes in stride(from: 0, to: bytes.count, by: 4).map { bytes.loadUnaligned(fromByteOffset: $0, as: Float.self) } }
    }

    /// The last row stands for all that is longer. `count` is at least 1.
    func row(for count: Int) -> [Float] {
        let row = min(count, rows.count / Self.width) - 1
        return Array(rows[row * Self.width..<(row + 1) * Self.width])
    }
}
