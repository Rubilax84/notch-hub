import CodeHosts
import Foundation
import HubKit

/// The requests, builds and troubles that the user is done with, by the marks that the hub keeps for all modules.
@MainActor
struct CodeSeen {
    private let marks: PutAway

    init(_ marks: PutAway) { self.marks = marks }

    func has(_ id: CodeItem.ID, _ want: CodeWant) -> Bool { marks.has(Self.name(id), want.what, since: want.since) }

    func has(_ login: CodeLogin, _ trouble: CodeTrouble) -> Bool { marks.has(Self.name(login), trouble.rawValue) }

    /// What the tile says of it. What else is wrong with it is still to be told.
    func put(_ row: CodeRow, at now: Date) { marks.put(Self.name(row.id), row.front.want.what, since: row.front.want.since, at: now) }

    func put(_ troubles: [CodeLogin: CodeTrouble], at now: Date) { troubles.forEach { marks.put(Self.name($0), $1.rawValue, at: now) } }

    func takeBack() { marks.takeBack() }

    /// `isWhole`: every login has told all of it. Until then an item that is missing may only not have been told of.
    func settle(_ book: CodeBook, _ troubles: [CodeLogin: CodeTrouble], isWhole: Bool, at now: Date) {
        let told = Dictionary(troubles.map { (Self.name($0), $1) }) { first, _ in first }
        let ids = Dictionary(book.items(at: now).map { (Self.name($0.id), $0.id) }) { first, _ in first }
        marks.forget(at: now) { mark in
            if let trouble = CodeTrouble(rawValue: mark.what) { return told[mark.id] != trouble }
            return ids[mark.id].map { book.wants($0, mark.what, at: now) == false } ?? isWhole
        }
    }

    private static func name(_ id: CodeItem.ID) -> String { [id.host, id.project, id.name].joined(separator: " ") }
    private static func name(_ login: CodeLogin) -> String { [login.host, login.profile].compactMap(\.self).joined(separator: " ") }
}
