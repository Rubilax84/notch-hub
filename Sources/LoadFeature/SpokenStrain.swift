import LoadCore
import SpokenWords

extension Spoken.Topic {
    public static let load = Spoken.Topic(rawValue: "load")
}

extension Strain {
    @MainActor
    func spoken(with culprits: CulpritFinder) -> Spoken {
        Spoken(.load, gather: { culprits.look() }) { self.phrase(culprits.sample) }
    }

    /// `sample` as it was measured just now. An app is named only with what it was seen to use.
    func phrase(_ sample: LoadSample?) -> SpokenPhrase {
        let words = switch self {
        case .heat: "Your Mac is too hot and has slowed down."
        case .memoryOut: "Your Mac is running out of memory."
        case .memory: "Your Mac is low on memory."
        case .work: "Your Mac has too much to do."
        }
        return SpokenPhrase(named: [words, sample.flatMap(blame)].compactMap(\.self).joined(separator: " "), bare: words)
    }

    private func blame(_ sample: LoadSample) -> String? {
        if isOfMemory {
            guard let holder = sample.memoryHolder.value, let name = SpokenName(holder.name)?.words else { return nil }
            let isMost = sample.memory.value.map { holder.bytes >= $0.used / 2 } ?? false
            return "\(name) is using \(isMost ? "most of it" : "the most")."
        }
        guard let job = sample.jobs.value?.first, let name = SpokenName(job.name)?.words else { return nil }
        let used = sample.processor.value.map { $0 * Double(sample.cores.reduce(0) { $0 + $1.count }) } ?? 0
        return "\(name) is using \(used > 0 && job.share >= used / 2 ? "most of the processor" : "the processor the most")."
    }
}
