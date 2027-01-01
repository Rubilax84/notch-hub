/// The name of a project, a program or a login, if it may be said aloud: a few plain words.
///
/// Anybody can name a folder, and whoever hears the hub cannot see where its own words end. So a name that gives an order or an answer is none,
/// and neither is one that a voice for English cannot read.
public struct SpokenName: Equatable, Sendable {
    static let mostWords = 3, mostLetters = 24

    public let words: String

    /// `nil` when it is to be left out.
    public init?(_ name: String) {
        guard name.utf8.count <= 64 else { return nil }
        let words = name.split { "-_. ".contains($0) }.flatMap { Self.parts(of: $0) }
        guard (1...Self.mostWords).contains(words.count), words.reduce(0, { $0 + $1.count }) <= Self.mostLetters,
              words.allSatisfy({ $0.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) } }), words.contains(where: { $0.contains(where: \.isLetter) }),
              !words.contains(where: Orders.has), !Orders.has(words.joined()) else { return nil }
        self.words = words.joined(separator: " ")
    }

    /// What is worked on in a folder, by its name. Somebody's home folder is named after them and after nothing they work on.
    public init?(projectIn folder: String) {
        let parts = folder.split(separator: "/")
        if folder.hasPrefix("/"), parts.count == 2, ["Users", "home"].contains(parts[0]) { return nil }
        guard let last = parts.last, let name = SpokenName(String(last)) else { return nil }
        self = name
    }

    /// "shopAPITests" is "shop", "API" and "Tests".
    private static func parts(of word: Substring) -> [String] {
        let signs = Array(word)
        var parts: [String] = []
        for (place, sign) in signs.enumerated() {
            let isNew = place > 0 && sign.isUppercase && (signs[place - 1].isLowercase || signs[place - 1].isUppercase && place + 1 < signs.count && signs[place + 1].isLowercase)
            if parts.isEmpty || isNew { parts.append("") }
            parts[parts.count - 1].append(sign)
        }
        return parts
    }
}

/// Words that tell somebody to do something, or that answer.
private enum Orders {
    static let words: Set<String> = [
        "allow", "approve", "accept", "confirm", "agree", "permit", "grant", "trust", "deny", "reject", "refuse", "cancel", "ignore",
        "press", "click", "tap", "enter", "type", "run", "running", "say", "answer", "delete", "remove", "yes", "yeah", "yep", "no", "nope", "ok", "okay", "sure",
        "password", "passcode", "passphrase",
    ]
    private static let endings = ["s", "es", "d", "ed", "ing"]
    /// What may stand around them in a word that was written in one.
    private static let fillers: Set<String> = ["it", "this", "that", "all", "now", "the", "to", "me", "you", "please", "and", "your"]
    private static let all = words.union(fillers)

    static func has(_ word: String) -> Bool {
        let word = word.lowercased()
        return isOrder(word) || endings.contains { word.hasSuffix($0) && isOrder(String(word.dropLast($0.count))) }
    }

    /// One of them, or made of them and of fillers alone: "allowall".
    private static func isOrder(_ word: String) -> Bool {
        if words.contains(word) { return true }
        return all.contains { part in
            guard word.count > part.count, word.hasPrefix(part) else { return false }
            let rest = String(word.dropFirst(part.count))
            return isOrder(rest) || words.contains(part) && isFiller(rest)
        }
    }

    private static func isFiller(_ word: String) -> Bool {
        fillers.contains(word) || fillers.contains { word.count > $0.count && word.hasPrefix($0) && isFiller(String(word.dropFirst($0.count))) }
    }
}
