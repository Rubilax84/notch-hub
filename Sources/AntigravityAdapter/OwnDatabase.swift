import Foundation
import SQLite3
import SystemWatch

/// A database of SQLite that the CLI writes to meanwhile. It is opened to read and closed at once: held open it would keep the CLI from tidying it up.
struct OwnDatabase {
    enum Trouble: Error, Equatable {
        /// The CLI has it to itself just now.
        case busy
        case unreadable
    }

    private let file: URL
    private let hasLog: () -> Bool

    /// `hasLog`: the file that SQLite writes into first is there.
    init(file: URL, hasLog: (() -> Bool)? = nil) {
        self.file = file
        self.hasLog = hasLog ?? { FileManager.default.fileExists(atPath: file.log.path(percentEncoded: false)) }
    }

    func read<Found>(_ ask: (Connection) throws(Failure) -> Found) throws(Trouble) -> Found {
        guard file.isOwnFile else { throw .unreadable }
        do {
            return try read(isSettled: false, ask)
        } catch {
            // Whoever may only read cannot open one whose log was tidied away, and the CLI does that while it runs. All is in the file itself then,
            // and nobody writes: whoever begins to makes a log first.
            guard error.isClosed, !hasLog() else { throw error.trouble }
        }
        let found: Found
        do { found = try read(isSettled: true, ask) } catch { throw error.trouble }
        guard !hasLog() else { throw .busy }
        return found
    }

    /// `isSettled`: the file does not change while it is read.
    private func read<Found>(isSettled: Bool, _ ask: (Connection) throws(Failure) -> Found) throws(Failure) -> Found {
        var list: OpaquePointer?
        let opened = sqlite3_open_v2(file.absoluteString + (isSettled ? "?immutable=1" : ""), &list, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX | SQLITE_OPEN_NOFOLLOW | SQLITE_OPEN_URI, nil)
        defer { sqlite3_close_v2(list) }
        guard opened == SQLITE_OK else { throw Failure(code: opened) }
        sqlite3_busy_timeout(list, 50)
        sqlite3_limit(list, SQLITE_LIMIT_LENGTH, 1_048_576)
        // A row is found by its key in a few steps. Whatever takes this many is not the database we know.
        sqlite3_progress_handler(list, 200_000, { _ in 1 }, nil)
        sqlite3_exec(list, "PRAGMA trusted_schema = OFF; PRAGMA query_only = ON", nil, nil, nil)
        return try ask(Connection(list: list))
    }

    /// What SQLite says went wrong.
    struct Failure: Error {
        let code: Int32
        var isClosed: Bool { code & 0xFF == SQLITE_CANTOPEN }
        var trouble: Trouble { [SQLITE_BUSY, SQLITE_LOCKED].contains(code & 0xFF) ? .busy : .unreadable }
    }

    /// Open for as long as it is asked.
    struct Connection {
        fileprivate let list: OpaquePointer?

        /// The first row for each of the keys, without those that have none.
        func rows<Found>(_ question: String, for keys: [String], _ make: (String, Row) -> Found) throws(Failure) -> [Found] {
            let statement = try prepare(question)
            defer { sqlite3_finalize(statement) }
            var found: [Found] = []
            for key in keys {
                sqlite3_reset(statement)
                sqlite3_bind_text(statement, 1, key, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) // SQLite makes its own copy
                if let row = try step(statement) { found.append(make(key, row)) }
            }
            return found
        }

        func first<Found>(_ question: String, _ make: (Row) -> Found) throws(Failure) -> Found? {
            let statement = try prepare(question)
            defer { sqlite3_finalize(statement) }
            return try step(statement).map(make)
        }

        private func prepare(_ question: String) throws(Failure) -> OpaquePointer? {
            var statement: OpaquePointer?
            let prepared = sqlite3_prepare_v2(list, question, -1, &statement, nil)
            guard prepared == SQLITE_OK else { throw Failure(code: prepared) }
            return statement
        }

        private func step(_ statement: OpaquePointer?) throws(Failure) -> Row? {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: Row(statement: statement)
            case SQLITE_DONE: nil
            case let code: throw Failure(code: code)
            }
        }
    }

    /// Good until the next one is asked for.
    struct Row {
        fileprivate let statement: OpaquePointer?
        func text(_ column: Int32) -> String { sqlite3_column_text(statement, column).map { String(cString: $0) } ?? "" }
        func number(_ column: Int32) -> Int { Int(sqlite3_column_int64(statement, column)) }
        func isSet(_ column: Int32) -> Bool { number(column) != 0 }
        func bytes(_ column: Int32) -> Data {
            sqlite3_column_blob(statement, column).map { Data(bytes: $0, count: Int(sqlite3_column_bytes(statement, column))) } ?? Data()
        }
    }
}

extension URL {
    /// Where SQLite writes first.
    var log: URL { deletingLastPathComponent().appending(path: lastPathComponent + "-wal", directoryHint: .notDirectory) }
}
