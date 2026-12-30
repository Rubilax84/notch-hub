/// The files that a patch of Codex names, each once: those it changes, and where it moves them to.
struct PatchedFiles {
    private static let heads = ["*** Add File: ", "*** Update File: ", "*** Delete File: ", "*** Move to: "]

    let paths: [String]

    init(_ patch: String) {
        var seen: Set<String> = []
        paths = patch.split(whereSeparator: \.isNewline).compactMap { line in
            Self.heads.first(where: line.hasPrefix).map { line.dropFirst($0.count).trimmingPrefix { $0 == " " } }.map(String.init)
        }.filter { seen.insert($0).inserted }
    }
}
