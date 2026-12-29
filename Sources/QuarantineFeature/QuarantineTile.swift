import HubKit
import HubStyle
import Quarantine
import SwiftUI

extension ModuleTile {
    /// `nil` when nothing is in quarantine and nothing dangerous was left, or the user is done with it.
    static func quarantine(_ store: QuarantineStore) -> ModuleTile? {
        guard !store.isPutAway, let front = QuarantineFront(store.shelf) else { return nil }
        return ModuleTile(
            id: "quarantine", width: .full, tint: store.news.isEmpty && !store.hasWord ? QuarantinePage.tint : .warning, opensPage: true,
            label: { "\(front.title), \(front.detail)" }, putAway: { store.putAway() }
        ) { _ in
            QuarantineTile(front: front).task { await store.look() }
        }
    }
}

/// The line that stands for all of it.
struct QuarantineFront: Equatable {
    let title: String
    let detail: String

    init?(_ shelf: QuarantineShelf?) {
        guard let shelf else { return nil }
        if let latest = shelf.things.last { // they come oldest first
            title = "\(QuarantineWords.things(shelf.things.count)) in quarantine"
            detail = [latest.name, latest.findings.first?.says].compactMap(\.self).joined(separator: " ")
        } else if let left = shelf.left.first {
            title = "Something dangerous was left in place"
            detail = left.place
        } else {
            return nil
        }
    }
}

private struct QuarantineTile: View {
    let front: QuarantineFront

    var body: some View {
        HStack(spacing: 10) {
            Badge(QuarantineWords.symbol, QuarantinePage.plate, size: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: front.title).font(.system(size: 13, weight: .semibold))
                Text(verbatim: front.detail).font(.system(size: 11)).foregroundStyle(.quiet)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(height: 50)
        .accessibilityHidden(true) // the tile says it
    }
}
