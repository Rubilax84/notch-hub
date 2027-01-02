import Foundation

/// The lines of a file that somebody writes on, each once it is finished. Only its beginning is kept, and where it stands.
struct LineBeginnings {
    /// The time and the kind of a line stand well within this.
    private static let length = 256
    private static let chunk = 262_144

    /// Up to where the file has been read.
    private(set) var offset: UInt64 = 0
    /// The line that is not finished yet: its beginning, and where that is in the file.
    private var line: [UInt8] = []
    private var start: UInt64 = 0

    /// Hands on each line that has been finished since the last time.
    mutating func readOn(_ handle: FileHandle, take: ([UInt8], Range<UInt64>) -> Void) {
        guard (try? handle.seek(toOffset: offset)) != nil else { return }
        // Each piece is given back before the next: a long session has hundreds of megabytes.
        while autoreleasepool(invoking: { takeNext(handle, take) }) {}
    }

    /// `false` at the end of the file.
    private mutating func takeNext(_ handle: FileHandle, _ take: ([UInt8], Range<UInt64>) -> Void) -> Bool {
        guard let data = try? handle.read(upToCount: Self.chunk), !data.isEmpty else { return false }
        data.withUnsafeBytes { bytes in
            var rest = bytes[...]
            while let end = rest.firstNewline {
                line += rest[..<end].prefix(Self.length - line.count)
                let place = offset + UInt64(end)
                take(line, start..<place)
                line.removeAll(keepingCapacity: true)
                start = place + 1
                rest = rest[(end + 1)...]
            }
            line += rest.prefix(Self.length - line.count)
        }
        offset += UInt64(data.count)
        return true
    }
}

private extension Slice<UnsafeRawBufferPointer> {
    /// `firstIndex(of:)` looks at one byte after the other, and a session has millions of them.
    var firstNewline: Int? {
        let bytes = UnsafeRawBufferPointer(rebasing: self)
        guard let start = bytes.baseAddress, let found = memchr(start, 0x0A, bytes.count) else { return nil }
        return startIndex + (UnsafeRawPointer(found) - start)
    }
}
