import SwiftUI

/// The top row of an open surface, on both sides of the camera: the way back, the title, a detail and the menu.
struct SurfaceHeader<Commands: View>: View {
    let title: HubTitle
    var detail: String?
    let cameraWidth: CGFloat
    @ViewBuilder let commands: Commands

    var body: some View {
        HStack(spacing: 0) { // two equal halves, so that nothing stands behind the camera
            HStack(spacing: 2) {
                if let back = title.back { BackButton(action: back).transition(.opacity) }
                Text(title.text)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                    .id(title.text)
                    .transition(Motion.swap)
            }
            .padding(.leading, title.back == nil ? 22 : 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: cameraWidth)
            HStack(spacing: 6) {
                if let detail {
                    Text(detail)
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                }
                Menu { commands } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(width: 26, height: 26)
                        .contentShape(.rect)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("More")
            }
            .padding(.trailing, 16)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .lineLimit(1)
    }
}

/// Escape does the same, whenever the surface has the keyboard. It never takes the keyboard by itself.
private struct BackButton: View {
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: 12, weight: .bold))
                .frame(width: 24, height: 24)
                .background(.white.opacity(isHovered ? 0.16 : 0), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .keyboardShortcut(.cancelAction)
        .accessibilityLabel("Back")
    }
}
