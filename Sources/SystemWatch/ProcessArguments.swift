import Foundation

/// The arguments of a process as `KERN_PROCARGS2` gives them: how many there are, the path of the program, zeros, then each with a zero behind it.
/// The environment follows and is not looked at.
struct ProcessArguments {
    private let bytes: UnsafeRawBufferPointer

    init(_ bytes: UnsafeRawBufferPointer) { self.bytes = bytes }

    func contains(anyOf words: Set<String>) -> Bool { contains(where: words.contains) }

    /// The name of the program does not count.
    func contains(where fits: (String) -> Bool) -> Bool {
        let head = MemoryLayout<Int32>.size
        guard bytes.count > head else { return false }
        let count = Int(bytes.loadUnaligned(as: Int32.self))
        var rest = bytes[head...].drop { $0 != 0 }.drop { $0 == 0 }
        for index in 0..<max(count, 0) {
            guard let end = rest.firstIndex(of: 0) else { return false }
            if index > 0, fits(String(decoding: rest[..<end], as: UTF8.self)) { return true }
            rest = rest[(end + 1)...]
        }
        return false
    }
}
