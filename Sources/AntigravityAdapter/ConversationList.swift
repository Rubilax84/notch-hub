import Core
import Foundation
import SQLite3
import SystemWatch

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

/// `conversation_summaries.db` of Antigravity CLI 1.6, a database of SQLite that the CLI writes to meanwhile. Undocumented.
/// It is opened to read, asked for the conversations named, and closed at once: held open it would keep the CLI from tidying it up.
struct ConversationList {
    enum Answer: Equatable {
        case conversations([Conversation])
        /// The CLI has it to itself just now.
        case busy
        case unreadable
    }

    /// Never the preview, which holds what was said.
    private static let question = """
        SELECT title, workspace_uris, status, has_waiting_steps, not_fully_idle, last_modified_time, non_top_level, parent_conversation_id
        FROM conversation_summaries WHERE conversation_id = ?1
        """

    private let file: URL
    private let hasLog: () -> Bool

    /// `hasLog`: the file that SQLite writes into first is there.
    init(file: URL, hasLog: (() -> Bool)? = nil) {
        self.file = file
        self.hasLog = hasLog ?? { FileManager.default.fileExists(atPath: file.log.path(percentEncoded: false)) }
    }

    func read(_ ids: Set<String>) -> Answer {
        guard file.isOwnFile else { return .unreadable }
        do {
            return .conversations(try read(ids, isSettled: false))
        } catch {
            // Whoever may only read cannot open a list whose log was tidied away, and the CLI does that while it runs. All is in the file itself then,
            // and nobody writes: whoever begins to makes a log first.
            guard error.isClosed, !hasLog() else { return error.answer }
        }
        do {
            let found = try read(ids, isSettled: true)
            return hasLog() ? .busy : .conversations(found)
        } catch { return error.answer }
    }

    /// `isSettled`: the file does not change while it is read.
    private func read(_ ids: Set<String>, isSettled: Bool) throws(Failure) -> [Conversation] {
        var list: OpaquePointer?
        let opened = sqlite3_open_v2(file.absoluteString + (isSettled ? "?immutable=1" : ""), &list, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX | SQLITE_OPEN_NOFOLLOW | SQLITE_OPEN_URI, nil)
        defer { sqlite3_close_v2(list) }
        guard opened == SQLITE_OK else { throw Failure(code: opened) }
        sqlite3_busy_timeout(list, 50)
        sqlite3_limit(list, SQLITE_LIMIT_LENGTH, 1_048_576)
        // A row is found by its key in a few steps. Whatever takes this many is not the list we know.
        sqlite3_progress_handler(list, 200_000, { _ in 1 }, nil)
        sqlite3_exec(list, "PRAGMA trusted_schema = OFF; PRAGMA query_only = ON", nil, nil, nil)

        var statement: OpaquePointer?
        let prepared = sqlite3_prepare_v2(list, Self.question, -1, &statement, nil)
        defer { sqlite3_finalize(statement) }
        guard prepared == SQLITE_OK else { throw Failure(code: prepared) }
        var found: [Conversation] = []
        for id in ids.sorted() {
            sqlite3_reset(statement)
            sqlite3_bind_text(statement, 1, id, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) // SQLite makes its own copy
            switch sqlite3_step(statement) {
            case SQLITE_ROW: found.append(Conversation(id: id, Row(statement: statement)))
            case SQLITE_DONE: break // just begun and not in the list yet
            case let code: throw Failure(code: code)
            }
        }
        return found
    }

    /// What SQLite says went wrong.
    private struct Failure: Error {
        let code: Int32
        var isClosed: Bool { code & 0xFF == SQLITE_CANTOPEN }
        var answer: Answer { [SQLITE_BUSY, SQLITE_LOCKED].contains(code & 0xFF) ? .busy : .unreadable }
    }
}

extension URL {
    /// Where SQLite writes first.
    var log: URL { deletingLastPathComponent().appending(path: lastPathComponent + "-wal", directoryHint: .notDirectory) }
}

private struct Row {
    let statement: OpaquePointer?
    func text(_ column: Int32) -> String { sqlite3_column_text(statement, column).map { String(cString: $0) } ?? "" }
    func isSet(_ column: Int32) -> Bool { sqlite3_column_int(statement, column) != 0 }
}

private extension Conversation {
    init(id: String, _ row: Row) {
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
