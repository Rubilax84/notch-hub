import CodeHosts
import Foundation
import HubKit

/// The requests and builds that the user is done with, by the marks that the hub keeps for all modules.
@MainActor
struct CodeSeen {
    private let marks: PutAway

    init(_ marks: PutAway) { self.marks = marks }

    func has(_ id: CodeItem.ID, _ want: CodeWant) -> Bool { marks.has(Self.name(id), want.what, since: want.since) }

    func put(_ row: CodeRow, at now: Date) {
        if let want = row.want { marks.put(Self.name(row.id), want.what, since: want.since, at: now) }
    }

    /// `isWhole`: every login has told all of it. Until then an item that is missing may only not have been told of.
    func settle(_ book: CodeBook, isWhole: Bool, at now: Date) {
        let ids = Dictionary(book.items(at: now).map { (Self.name($0.id), $0.id) }) { first, _ in first }
        marks.forget(at: now) { mark in ids[mark.id].map { book.wants($0, mark.what, at: now) == false } ?? isWhole }
    }

    private static func name(_ id: CodeItem.ID) -> String { [id.host, id.project, id.name].joined(separator: " ") }
}
