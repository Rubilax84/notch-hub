/// Keeps the punctuation, which the model needs to hear where a sentence pauses and rises, and which espeak leaves out.
/// The text is cut at its marks, the pieces are pronounced and the marks put back between them, as phonemizer 3.6 does it for kokoro_onnx:
/// the model was trained on what comes of that.
enum Punctuation {
    private static let marks: Set<Unicode.Scalar> = Set(";:,.!?¡¿—…\"«»“”(){}[]".unicodeScalars)
    /// Between two digits they belong to the number.
    private static let decimal: Set<Unicode.Scalar> = [",", "."]
    /// Those that do not end what is said: the words on both sides are pronounced as if they were not there.
    private static let inline: Set<Unicode.Scalar> = Set("\"«»“”(){}[]".unicodeScalars)

    enum Part: Equatable { case words(String), marks(String) }

    /// The text with the sounds of its words in the place of the words. `pronounce` gives those of some words, with a space between them.
    static func pronounced(_ text: String, by pronounce: (String) -> String) -> String {
        let parts = parts(of: text)
        var sounds = parts.map { part -> String in if case .words(let words) = part { pronounce(words) } else { "" } }
        for group in groups(in: parts) {
            let together = group.map { index -> String in if case .words(let words) = parts[index] { words } else { "" } }.joined(separator: " ")
            guard let apart = cut(pronounce(together), like: group.map { sounds[$0] }) else { continue }
            for (index, sound) in zip(group, apart) { sounds[index] = sound }
        }
        return zip(parts, sounds).map { part, sound in if case .marks(let marks) = part { marks } else { sound } }.joined()
    }

    /// Marks have the spaces around them with them.
    static func parts(of text: String) -> [Part] {
        let all = Array(text.unicodeScalars)
        func isMark(_ at: Int) -> Bool {
            guard marks.contains(all[at]) else { return false }
            return !(decimal.contains(all[at]) && at > 0 && isDigit(all[at - 1]) && at + 1 < all.count && isDigit(all[at + 1]))
        }
        var parts: [Part] = [], words = String.UnicodeScalarView(), at = 0
        while at < all.count {
            var end = at, hasMark = false
            while end < all.count, all[end].properties.isWhitespace || isMark(end) {
                hasMark = hasMark || isMark(end)
                end += 1
            }
            if hasMark {
                if !words.isEmpty { parts.append(.words(String(words))) }
                words = String.UnicodeScalarView()
                parts.append(.marks(String(String.UnicodeScalarView(all[at..<end]))))
            } else {
                end = max(end, at + 1)
                words.append(contentsOf: all[at..<end])
            }
            at = end
        }
        return words.isEmpty ? parts : parts + [.words(String(words))]
    }

    private static func isDigit(_ sign: Unicode.Scalar) -> Bool { ("0"..."9").contains(sign) }

    /// Words with nothing but inline marks between them, by their places.
    private static func groups(in parts: [Part]) -> [[Int]] {
        var groups: [[Int]] = []
        for (index, part) in parts.enumerated() {
            guard case .words = part else { continue }
            if index >= 2, groups.last?.last == index - 2, case .marks(let marks) = parts[index - 1],
               marks.unicodeScalars.allSatisfy({ inline.contains($0) || $0.properties.isWhitespace }) {
                groups[groups.count - 1].append(index)
            } else {
                groups.append([index])
            }
        }
        return groups.filter { $0.count > 1 }
    }

    /// Words that were pronounced together, cut so that each part has as many as when it was pronounced alone. `nil` when the numbers do not
    /// agree: espeak joins some words and takes others apart, and then nobody can tell where a mark was.
    private static func cut(_ sound: String, like alone: [String]) -> [String]? {
        var words = sound.split(separator: " ")[...]
        let counts = alone.map { $0.split(separator: " ").count }
        guard !counts.contains(0), counts.reduce(0, +) == words.count else { return nil }
        return counts.map { count in
            defer { words = words.dropFirst(count) }
            return words.prefix(count).joined(separator: " ")
        }
    }
}
