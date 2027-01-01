/// A command that is plain enough to be named aloud. Whoever only hears it takes it for the whole of what will run, so with any doubt there is none:
/// then it is "a command", and the card has every letter of it.
struct SpokenCommand: Equatable {
    /// What may be named, by the program. Each does what its name says, whatever follows it.
    private static let known: [String: Set<String>] = [
        "git": ["push", "commit", "pull", "merge", "rebase"],
        "npm": ["install", "test"], "pnpm": ["install", "test"], "yarn": ["install", "test"],
        "swift": ["build", "test"], "cargo": ["build", "test"],
        "docker": ["build", "push", "pull"],
    ]
    /// Besides letters and digits. No sign with which a shell makes something else of a line: quotes, operators, redirections, substitutions, line breaks.
    private static let signs: Set<Character> = [" ", "-", "_", ".", "/", ":", "=", "@", "+", ",", "~", "%", "*", "?"]

    /// After "is asking to".
    let words: String

    init?(_ line: String) {
        guard line.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) || Self.signs.contains($0) }) else { return nil }
        let words = line.split(separator: " ").map(String.init)
        guard words.count > 1 else { return nil }
        if words[0] == "rm" {
            guard words.dropFirst().contains(where: { !$0.hasPrefix("-") }) else { return nil }
            self.words = "delete files"
        } else {
            guard Self.known[words[0]]?.contains(words[1]) == true else { return nil }
            self.words = "run \(words[0]) \(words[1])"
        }
    }
}
