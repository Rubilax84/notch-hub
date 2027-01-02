import Core
import Foundation

/// A conversation as the CLI's own list has it.
struct Conversation: Equatable {
    let id: String
    let title: String
    let folder: URL
    let activity: Session.Activity
    let changed: Date?
    /// Started to print one answer, or by another conversation.
    let isBackground: Bool
}

/// `conversation_summaries.db` of Antigravity CLI 1.6, asked for the conversations named. Undocumented.
struct ConversationList {
    /// Never the preview, which holds what was said.
    private static let question = """
        SELECT title, workspace_uris, status, has_waiting_steps, not_fully_idle, last_modified_time, non_top_level, parent_conversation_id
        FROM conversation_summaries WHERE conversation_id = ?1
        """

    let database: OwnDatabase

    /// One that has just begun is not in the list yet.
    func read(_ ids: Set<String>) throws(OwnDatabase.Trouble) -> [Conversation] {
        try database.read { (list) throws(OwnDatabase.Failure) in try list.rows(Self.question, for: ids.sorted(), Conversation.init) }
    }
}

private extension Conversation {
    init(id: String, _ row: OwnDatabase.Row) {
        self.id = id
        title = row.text(0)
        // A conversation may have no folder of its own.
        folder = Self.folder(row.text(1)) ?? FileManager.default.homeDirectoryForCurrentUser
        activity = Self.activity(row.text(2), isWaiting: row.isSet(3), goesOn: row.isSet(4))
        changed = Self.time(row.text(5))
        isBackground = row.isSet(6) || !row.text(7).isEmpty
    }

    static func folder(_ list: String) -> URL? {
        let places = (try? JSONDecoder().decode([String].self, from: Data(list.utf8))) ?? []
        return places.lazy.compactMap { URL(string: $0) }.first { $0.isFileURL && $0.path.hasPrefix("/") }
            .map { URL(filePath: $0.path(percentEncoded: false), directoryHint: .isDirectory) }
    }

    /// `goesOn`: the turn is over and something that it has started is not. The CLI itself calls that working.
    static func activity(_ status: String, isWaiting: Bool, goesOn: Bool) -> Session.Activity {
        if isWaiting { return .waiting }
        switch status {
        case "CASCADE_RUN_STATUS_RUNNING", "CASCADE_RUN_STATUS_BUSY", "CASCADE_RUN_STATUS_CANCELING": return .working
        case "CASCADE_RUN_STATUS_IDLE": return goesOn ? .working : .idle
        default: return .unknown
        }
    }

    /// "2026-12-28 09:40:06.533411+00:00". A row that has never been written has the year 1.
    static func time(_ text: String) -> Date? {
        let date = try? Date(text.replacing(" ", with: "T"), strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))
        return date.flatMap { $0.timeIntervalSince1970 > 0 ? $0 : nil }
    }
}
