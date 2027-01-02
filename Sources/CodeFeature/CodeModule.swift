import CodeHosts
import Foundation
import HubKit
import HubStyle
import NotchShell

extension HubModule {
    /// Pull requests, merge requests and builds. `open` shows a page, and tells whether it could.
    /// `needs` says what it takes for somebody to be signed in.
    public static func code(_ store: CodeStore, changes: ModuleChanges, needs: String, open: @escaping (URL) -> Bool) -> HubModule {
        HubModule(
            id: ID("code"), name: "Code", changes: changes, run: { await store.follow() },
            glance: { Glance(store.list, store.tidings) }, happenings: { store.list.told(with: store.tidings).map(\.happening) },
            openNote: { id in store.list.told(with: store.tidings).first { $0.noteID == id }?.item.link.map { open($0.url) } ?? false },
            section: ModuleSection(
                tiles: { ModuleTile.code(store).map { [$0] } ?? [] }, seen: { store.markSeen() },
                closed: ClosedTiles(areThere: { store.hasPutAway }, show: { store.takeBack() })
            ) { dismiss in
                CodePage(store: store) { link in if open(link.url) { dismiss() } }
            },
            opened: { store.opened() }, lack: { store.isNobodySignedIn ? needs : nil }
        )
    }
}

extension Glance {
    /// What needs fixing, for as long as it does and somebody still works at it. Else the reviews asked since the hub was last open. The words name
    /// the most urgent for a moment, all the rest says only how many.
    init?(_ list: CodeList, _ tidings: CodeTidings) {
        let told = list.told(with: tidings)
        guard let first = told.first else { return nil }
        let count = told.count { $0.kind == first.kind }
        if first.kind == .broken {
            self.init(first, .warning, count, "to fix", "\(count) \(count == 1 ? "request or build needs" : "requests or builds need") fixing", state: "To fix")
        } else {
            self.init(first, .news, count, count == 1 ? "review" : "reviews", "\(count) \(count == 1 ? "review" : "reviews") requested", state: "Review")
        }
    }

    private init(_ row: CodeRow, _ urgency: Urgency, _ count: Int, _ word: String, _ label: String, state: String) {
        let shown = min(count, 99), title = row.item.request == nil ? "Build on \(row.item.title)" : row.item.title
        self.init(
            urgency: urgency, symbol: row.kind.symbol, color: row.kind.color, text: shown.formatted(), words: "\(shown) \(word)", label: label,
            note: Note(id: row.noteID, title: title, state: state, color: row.kind.color)
        )
    }
}

private extension CodeList {
    /// What the closed notch has to tell, the most urgent first. Nothing that the user has put away.
    func told(with tidings: CodeTidings) -> [CodeRow] {
        rows.filter { $0.kind == .broken } + rows.filter { $0.kind == .asked && tidings.reviews.contains($0.id) }
    }
}

private extension CodeRow {
    var happening: Happening {
        Happening(noteID, time: front.want.since.map { .began($0.timeIntervalSince1970) } ?? front.began.map { .moved($0.timeIntervalSince1970) }, kind == .broken ? .failure : .news, kind == .broken ? Palette.red : Palette.purple, spoken: spoken, phone: phone)
    }

    var noteID: String { [id.host, id.project, id.name, front.want.what].joined(separator: " ") }
}
