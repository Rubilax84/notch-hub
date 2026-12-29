import CodeHosts
import Foundation
import HubKit
import NotchShell

extension HubModule {
    /// Pull requests, merge requests and builds. `open` shows a page, and tells whether it could.
    /// `needs` says what it takes for somebody to be signed in.
    public static func code(_ store: CodeStore, changes: ModuleChanges, needs: String, open: @escaping (URL) -> Bool) -> HubModule {
        HubModule(
            id: ID("code"), name: "Code", changes: changes, run: { await store.follow() }, glance: { Glance(store.list, store.tidings) },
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
    /// What needs fixing, for as long as it does and somebody still works at it. Else the reviews asked since the hub was last open. It says how many, and nothing of what they are called.
    init?(_ list: CodeList, _ tidings: CodeTidings) {
        let broken = list.count(of: .broken), asked = list.rows.count { $0.kind == .asked && tidings.reviews.contains($0.id) }
        if broken > 0 {
            self.init(.broken, .warning, broken, "to fix", "\(broken) \(broken == 1 ? "request or build needs" : "requests or builds need") fixing")
        } else if asked > 0 {
            self.init(.asked, .news, asked, asked == 1 ? "review" : "reviews", "\(asked) \(asked == 1 ? "review" : "reviews") requested")
        } else {
            return nil
        }
    }

    private init(_ kind: CodeGroup.Kind, _ urgency: Urgency, _ count: Int, _ word: String, _ label: String) {
        let shown = min(count, 99)
        self.init(urgency: urgency, symbol: kind.symbol, color: kind.color, text: shown.formatted(), words: "\(shown) \(word)", label: label, note: Note(id: "\(word) \(count)", title: "\(shown) \(word)", detail: "Code"))
    }
}
