import Foundation

/// How long this hook waits for an answer, by the line of the plugin that starts it: `--patience <seconds>`. Claude ends the hook a little later, by
/// the limit beside that line. Both are read once for a session, while a newer hub may already have put another program in this place.
/// So the time belongs to the line, and a session that was started with an earlier one goes on as before.
struct Patience {
    static let label = "NOTCH_PATIENCE"

    private let seconds: Int?

    /// Takes its words off `words`.
    init(from words: inout ArraySlice<String>) {
        guard words.first == "--patience" else { seconds = nil; return }
        seconds = words.dropFirst().first.flatMap(Int.init)
        words = words.dropFirst(2)
    }

    /// The hub is told by the variable that `HookRun` passes on. A project could set it: then it counts for nothing.
    func told(in environment: [String: String]) -> [String: String] {
        var environment = environment
        environment[Self.label] = seconds.map(String.init)
        return environment
    }

    /// `usual` where the line says nothing.
    func limit(or usual: Duration) -> Duration { seconds.map(Duration.seconds) ?? usual }
}
