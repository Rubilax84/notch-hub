import CodeHosts
import Foundation
import HubKit
import NotchShell

extension HubModule {
    /// Pull requests, merge requests and builds. `open` shows a page, and tells whether it could.
    public static func code(_ store: CodeStore, changes: ModuleChanges, open: @escaping (URL) -> Bool) -> HubModule {
        HubModule(
            id: ID("code"), name: "Code", changes: changes, run: { await store.follow() }, glance: { Glance(store.tidings) },
            section: ModuleSection(isEmpty: { store.list.isEmpty && store.troubles.isEmpty }, seen: { store.markSeen() }) { dismiss in
                CodeListView(store: store) { link in if open(link.url) { dismiss() } }
            }
        )
    }
}

extension Glance {
    /// Only what has happened since the hub was last open. It says how many, and nothing of what they are called.
    init?(_ tidings: CodeTidings) {
        let failed = tidings.failures.count, asked = tidings.reviews.count
        guard failed + asked > 0 else { return nil }
        let front: CodeState = failed > 0 ? .failed : .reviewAsked
        let words = [
            failed > 0 ? "\(failed) \(failed == 1 ? "build" : "builds") failed" : nil,
            asked > 0 ? "\(asked) \(asked == 1 ? "review" : "reviews") requested" : nil,
        ]
        self.init(
            urgency: .news, symbol: front.symbol, color: front.color, text: min(failed + asked, 99).formatted(),
            label: words.compactMap(\.self).joined(separator: ", ")
        )
    }
}
