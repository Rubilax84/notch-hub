import Foundation

/// Lines are told by their bytes: a long session has very many, and hardly any is worth making a text of. Within a text every quotation mark has a
/// backslash before it, so nothing that was said can look like a mark with one in it.
extension UInt8 {
    static let quote = UInt8(ascii: "\"")
}

extension ArraySlice<UInt8> {
    /// The first one.
    func place(of mark: [UInt8]) -> Range<Int>? {
        withUnsafeBytes { bytes in
            guard let start = bytes.baseAddress, let found = memmem(start, bytes.count, mark, mark.count) else { return nil }
            let place = startIndex + (UnsafeRawPointer(found) - start)
            return place..<place + mark.count
        }
    }

    func ends(in mark: [UInt8]) -> Bool { suffix(mark.count).elementsEqual(mark) }
}
