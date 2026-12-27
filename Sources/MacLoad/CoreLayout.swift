import Foundation
import IOKit

/// Which cores are of which kind, and what the kinds are called.
enum CoreLayout {
    struct Kind: Equatable {
        /// As macOS calls it: "Super", "Performance", "Efficiency".
        var name: String
        /// The letter of the chip's own names: "P" in `PCPU0`.
        var letter: Character
        /// Their numbers among all cores.
        var cores: [Int]
    }

    /// The fastest first. Empty when macOS does not tell them apart in a way we understand: then there is one figure for all.
    static func kinds() -> [Kind] { kinds(names: names(), letters: letters()) }

    static func kinds(names: [(name: String, count: Int)], letters: [Int: Character]) -> [Kind] {
        let cores = Dictionary(grouping: letters.keys, by: { letters[$0]! })
        // From the fastest to the slowest, as the levels of performance are numbered.
        let order = "PME".filter { cores[$0] != nil }
        guard order.count == cores.count, order.count == names.count else { return [] }
        let kinds = zip(names, order).map { Kind(name: $0.name, letter: $1, cores: cores[$1]!.sorted()) }
        return zip(kinds, names).allSatisfy { $0.cores.count == $1.count } ? kinds : []
    }

    private static func names() -> [(name: String, count: Int)] {
        (0..<(Sysctl.number("hw.nperflevels") ?? 0)).compactMap { level in
            guard let name = Sysctl.text("hw.perflevel\(level).name"), let count = Sysctl.number("hw.perflevel\(level).logicalcpu") else { return nil }
            return (name, count)
        }
    }

    private static func letters() -> [Int: Character] {
        let cpus = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/cpus")
        guard cpus != 0 else { return [:] }
        defer { IOObjectRelease(cpus) }
        var children: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(cpus, "IODeviceTree", &children) == KERN_SUCCESS else { return [:] }
        defer { IOObjectRelease(children) }
        var letters: [Int: Character] = [:]
        while case let core = IOIteratorNext(children), core != 0 {
            defer { IOObjectRelease(core) }
            func property(_ name: String) -> Any? {
                IORegistryEntryCreateCFProperty(core, name as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
            }
            guard let number = property("logical-cpu-id") as? Int, let kind = property("cluster-type") as? Data, let letter = kind.first else { continue }
            letters[number] = Character(Unicode.Scalar(letter))
        }
        return letters
    }
}
