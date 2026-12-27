import SwiftUI

@MainActor @Observable
final class SurfaceModel {
    var mode = NotchMode.collapsed
    var signal: HubSignal
    var surface: Surface
    /// What is drawn now, without the empty rest of the window.
    @ObservationIgnored var drawnSize = CGSize.zero

    init(signal: HubSignal, surface: Surface) {
        self.signal = signal
        self.surface = surface
    }

    var layout: SurfaceLayout { SurfaceLayout(surface: surface, isQuiet: signal.state == .quiet) }
}

/// The black surface around the camera: a compact row, and the feature's content under it when open.
struct SurfaceView<Content: View>: View {
    let model: SurfaceModel
    let title: String
    let onHover: (Bool) -> Void
    let onClick: () -> Void
    @ViewBuilder let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isOpen: Bool { model.mode.isOpen }
    private var shape: NotchShape {
        NotchShape(
            flare: model.layout.flare(isOpen: isOpen),
            bottomRadius: model.layout.bottomRadius(isOpen: isOpen),
            roundsTop: model.surface == .capsule
        )
    }

    var body: some View {
        ZStack(alignment: .top) {
            if isOpen {
                VStack(spacing: 0) {
                    header.frame(height: model.layout.rowHeight(isOpen: true))
                    content()
                }
                .frame(width: SurfaceLayout.openWidth)
                .transition(Motion.content(scale: model.layout.compactWidth / SurfaceLayout.openWidth))
            } else {
                compactRow
                    .frame(width: model.layout.compactWidth, height: model.layout.rowHeight(isOpen: false))
                    .transition(Motion.compact)
            }
        }
        .frame(width: isOpen ? SurfaceLayout.openWidth : model.layout.compactWidth, alignment: .top)
        .padding(.horizontal, model.layout.flare(isOpen: isOpen))
        .clipShape(shape)
        .background {
            SurfaceBackground(shape: shape, isOpen: isOpen, housingHeight: model.layout.cameraWidth > 0 ? model.layout.rowHeight(isOpen: isOpen) : 0)
        }
        .contentShape(shape)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { model.drawnSize = $0 }
        .onHover(perform: onHover)
        .onTapGesture(perform: onClick)
        .contextMenu { quitButton }
        .animation(isOpen ? Motion.opening : Motion.closing, value: model.mode)
        .animation(Motion.change, value: model.signal)
        .transaction { if reduceMotion { $0.animation = nil } }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
    }

    private var header: some View {
        HStack {
            Text(title).font(.headline)
            Spacer(minLength: model.layout.cameraWidth)
            Menu { quitButton } label: { Image(systemName: "ellipsis") }
                .menuStyle(.button)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.small)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("More")
        }
        .padding(.leading, 20)
        .padding(.trailing, 14)
    }

    private var compactRow: some View {
        CompactRow(signal: model.signal, cameraWidth: model.layout.cameraWidth)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(model.signal.label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, onClick)
    }

    private var quitButton: some View {
        Button("Quit Notch Hub") { NSApplication.shared.terminate(nil) }
    }
}

/// One symbol and one number, snug around the camera.
private struct CompactRow: View {
    let signal: HubSignal
    let cameraWidth: CGFloat

    var body: some View {
        if let look = signal.state.look {
            HStack(spacing: 0) {
                Image(systemName: look.symbol)
                    .foregroundStyle(look.color)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: signal.state == .waiting) // once, when a session starts to wait
                    .frame(width: SurfaceLayout.sideWidth)
                Color.clear.frame(width: cameraWidth)
                Text(signal.count, format: .number)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .frame(width: SurfaceLayout.sideWidth)
            }
            .font(.system(.callout, weight: .semibold))
            .lineLimit(1)
            .transition(Motion.compact)
        } else {
            Color.clear
        }
    }
}

extension HubSignal.State {
    /// `nil` for quiet: then nothing is drawn beside the camera.
    public var look: (symbol: String, color: Color)? {
        switch self {
        case .quiet: nil
        case .working: ("ellipsis.circle.fill", .blue)
        case .finished: ("checkmark.circle.fill", .green)
        case .waiting: ("exclamationmark.circle.fill", .orange)
        }
    }
}
