import HubKit
import HubStyle
import NotchShell
import Observation
import SwiftUI

extension HubModule {
    /// A line in the hub while a new version waits and new versions are looked for. Nothing is loaded or installed before a yes in the window that a click brings up.
    public static func update(_ store: UpdateStore) -> HubModule {
        let changes = ModuleChanges()
        return HubModule(
            id: ID("update"), name: "Update", changes: changes,
            run: { for await _ in Observations({ store.offered }) { changes.tell() } },
            glance: { store.offered.flatMap { $0 == store.seen ? nil : Glance(update: $0) } },
            section: ModuleSection(tiles: { store.offered.map { [.update($0) { store.check() }] } ?? [] }, seen: { store.closed(); changes.tell() })
        )
    }
}

private enum Look { static let symbol = "arrow.down" }

extension Glance {
    init(update version: String) {
        self.init(urgency: .news, symbol: Look.symbol, color: Palette.blue, words: "Version \(version)", label: "Version \(version) of Notch Hub is ready")
    }
}

extension ModuleTile {
    static func update(_ version: String, look: @escaping @MainActor () -> Void) -> ModuleTile {
        let title = "Version \(version) is ready", detail = "See what is new and install it"
        return ModuleTile(id: "update", width: .full, tint: Tint(Palette.blue, Palette.cyan, strength: 0.34)) { dismiss in
            HStack(spacing: 10) {
                HStack(spacing: 10) {
                    Badge(Look.symbol, [Palette.blue, Palette.cyan], size: 26)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: title).font(.system(size: 13, weight: .semibold))
                        Text(verbatim: detail).font(.system(size: 11)).foregroundStyle(.quiet)
                    }
                    .lineLimit(1)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                // The window comes up in the middle of the screen, where the open hub would lie over it.
                Button("Look") { dismiss(); look() }.buttonStyle(PillButtonStyle())
            }
            .padding(.horizontal, 12)
            .frame(height: 50)
        }
    }
}
