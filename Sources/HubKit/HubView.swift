import NotchShell
import SwiftUI

/// What the open hub shows: the page that wants attention, or the modules one below the other.
public struct HubView: View {
    private let hub: ModuleHub
    private let page: HubPage
    private let dismiss: () -> Void

    public init(hub: ModuleHub, page: HubPage, dismiss: @escaping () -> Void) {
        self.hub = hub
        self.page = page
        self.dismiss = dismiss
    }

    public var body: some View {
        switch page {
        case .overview: Overview(sections: hub.sections, dismiss: dismiss)
        case .attention:
            if let module = hub.attending, let attention = module.attention {
                attention.content(dismiss).id(module.id)
            }
        }
    }
}

private struct Overview: View {
    let sections: [HubModule]
    let dismiss: () -> Void
    @Environment(\.contentHeightLimit) private var heightLimit

    var body: some View {
        if sections.isEmpty {
            Text("Nothing is going on")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(sections) { module in
                        // A single one is named in the top row already.
                        if sections.count > 1 { heading(module.name) }
                        module.section?.content(dismiss)
                    }
                }
                .animation(Motion.change, value: sections.map(\.id))
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollEdgeEffectStyle(.soft, for: .vertical)
            .frame(maxHeight: heightLimit)
            .fixedSize(horizontal: false, vertical: true) // as tall as the modules, up to the limit
        }
    }

    private func heading(_ name: String) -> some View {
        Text(name)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, 20)
            .padding(.top, 6)
    }
}
