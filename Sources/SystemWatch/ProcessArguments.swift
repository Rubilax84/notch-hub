import Foundation

/// The arguments of a process as `KERN_PROCARGS2` gives them: how many there are, the path of the program, zeros, then each with a zero behind it.
/// The environment follows in the same way. Keys may stand there, so it is only ever asked for one variable by its name.
struct ProcessArguments {
    private let bytes: UnsafeRawBufferPointer

    init(_ bytes: UnsafeRawBufferPointer) { self.bytes = bytes }

    func contains(anyOf words: Set<String>) -> Bool { contains(where: words.contains) }

    /// The name of the program does not count.
    func contains(where fits: (String) -> Bool) -> Bool {
        var isFound = false
        walk { index, text in
            guard index < count else { return false }
            isFound = index > 0 && fits(String(decoding: text, as: UTF8.self))
            return !isFound
        }
        return isFound
    }

    /// The first of this name. Nothing is made of the others.
    func variable(_ name: String) -> String? {
        let start = Array((name + "=").utf8)
        var value: String?
        walk { index, text in
            guard index >= count else { return true }
            if text.starts(with: start) { value = String(decoding: text.dropFirst(start.count), as: UTF8.self) }
            return value == nil && !text.isEmpty // an empty one is the end
        }
        return value
    }

    private static let head = MemoryLayout<Int32>.size
    /// Of the arguments, with the name of the program.
    private var count: Int { bytes.count > Self.head ? max(Int(bytes.loadUnaligned(as: Int32.self)), 0) : 0 }

    /// The arguments and then the variables, for as long as `goesOn` says so.
    private func walk(_ goesOn: (Int, Slice<UnsafeRawBufferPointer>) -> Bool) {
        guard bytes.count > Self.head else { return }
        var rest = bytes[Self.head...].drop { $0 != 0 }.drop { $0 == 0 }, index = 0
        while let end = rest.firstIndex(of: 0), goesOn(index, rest[..<end]) {
            rest = rest[(end + 1)...]
            index += 1
        }
    }
}
