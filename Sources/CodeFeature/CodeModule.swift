import CodeHosts
import Foundation
import HubKit
import NotchShell

extension HubModule {
    /// Pull requests, merge requests and builds. `open` shows a page, and tells whether it could.
    public static func code(_ store: CodeStore, changes: ModuleChanges, open: @escaping (URL) -> Bool) -> HubModule {
        HubModule(
            id: ID("code"), name: "Code", changes: changes, run: { await store.follow() }, glance: { Glance(store.tidings) },
            section: ModuleSection(tiles: { ModuleTile.code(store).map { [$0] } ?? [] }, seen: { store.markSeen() }) { dismiss in
                CodePage(store: store) { link in if open(link.url) { dismiss() } }
            }
        )
    }
}

extension Glance {
    /// Only what has happened since the hub was last open. It says how many, and nothing of what they are called.
    init?(_ tidings: CodeTidings) {
        let failed = tidings.failures.count, asked = tidings.reviews.count
        guard failed + asked > 0 else { return nil }
        let kind: CodeGroup.Kind = failed > 0 ? .broken : .asked
        let words = [
            failed > 0 ? "\(failed) \(failed == 1 ? "build" : "builds") failed" : nil,
            asked > 0 ? "\(asked) \(asked == 1 ? "review" : "reviews") requested" : nil,
        ]
        self.init(
            urgency: .news, symbol: failed > 0 ? "xmark.circle.fill" : "eye.circle.fill", color: kind.color, text: min(failed + asked, 99).formatted(),
            label: words.compactMap(\.self).joined(separator: ", ")
        )
    }
}
