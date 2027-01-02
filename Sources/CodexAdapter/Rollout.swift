import Foundation

/// The file in which Codex 0.180 writes down a session, one JSON object to a line. The format is undocumented. The conversation is in it too:
/// of each line only the beginning is looked at, which tells its kind, and nothing of the rest is kept.
struct Rollout {
    /// The first line.
    struct Head: Equatable {
        let id: String
        let folder: String
        /// The user talks to it, in a terminal or an editor. Others were started by a program or by another session.
        let isForTheUser: Bool
        /// Codex looks through the requests of another session in it ("Approve for me").
        let isReviewer: Bool

        /// `source` is the word that tells who has started it, where there is one, and `helper` the name of what another session has started.
        init(id: String, folder: String, source: String?, helper: String? = nil) {
            self.id = id
            self.folder = folder
            isForTheUser = ["cli", "vscode"].contains(source)
            isReviewer = helper == "guardian"
        }
    }

    private static let headLimit = 1_048_576

    private(set) var head: Head?
    /// The first line is still being written.
    private(set) var isJustBegun = false

    private let file: URL
    private var lines = LineBeginnings()
    private var turns = RolloutTurns()

    var isWorking: Bool { turns.isWorking }
    /// Since when it works or rests.
    var since: Date { turns.since }
    /// When something that the agent had asked to be done was last over, or refused.
    var lastResult: Date? { turns.lastResult }
    /// How the last turn ended, `nil` while one goes on.
    var ending: TurnEnding? { turns.end.map { TurnEnding(file: file, line: $0) } }

    init(_ file: URL) { self.file = file }

    /// Takes in what has been written since the last time.
    mutating func readOn() {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return }
        defer { try? handle.close() }
        if head == nil { readHead(handle) }
        guard let end = try? handle.seekToEnd() else { return }
        if end < lines.offset { // written anew
            lines = LineBeginnings()
            turns.startOver()
        }
        if end > lines.offset { lines.readOn(handle) { turns.take($0, at: $1) } }
    }

    private mutating func readHead(_ handle: FileHandle) {
        guard (try? handle.seek(toOffset: 0)) != nil else { return }
        let data = (try? handle.read(upToCount: Self.headLimit)) ?? Data() // nothing at all in an empty file
        let end = data.firstIndex(of: 0x0A)
        isJustBegun = end == nil && data.count < Self.headLimit
        guard let end, let first = try? JSONDecoder().decode(FirstLine.self, from: data[..<end]), first.type == "session_meta" else { return }
        head = Head(id: first.payload.id, folder: first.payload.cwd, source: first.payload.source?.word, helper: first.payload.source?.helper)
        turns.begin(first.timestamp)
    }
}

private struct FirstLine: Decodable {
    struct Payload: Decodable {
        let id: String
        let cwd: String
        let source: Source?
    }

    /// A word, or for a session that another one has started an object.
    struct Source: Decodable {
        private struct Started: Decodable {
            struct Helper: Decodable { let other: String }
            let subagent: Helper
        }

        let word: String?
        let helper: String?

        init(from decoder: any Decoder) throws {
            word = try? decoder.singleValueContainer().decode(String.self)
            helper = (try? Started(from: decoder))?.subagent.other
        }
    }

    let timestamp: String?
    let type: String
    let payload: Payload
}
