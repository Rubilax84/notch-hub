import SwiftUI

/// Where an open surface stands. A content that must notice being moved can watch it.
public struct DisplayPlace: Equatable, Sendable {
    let display: Screen.ID
    let frame: CGRect

    init(_ screen: Screen) { (display, frame) = (screen.id, screen.frame) }
}

extension EnvironmentValues {
    @Entry public var displayPlace: DisplayPlace?
}

@MainActor @Observable
final class SurfaceModel {
    var mode = NotchMode.collapsed
    var signal: HubSignal
    var surface: Surface
    var place: DisplayPlace
    /// What is drawn now, without the empty rest of the window.
    @ObservationIgnored var drawnSize = CGSize.zero

    init(signal: HubSignal, surface: Surface, place: DisplayPlace) {
        self.signal = signal
        self.surface = surface
        self.place = place
    }

    var layout: SurfaceLayout { SurfaceLayout(surface: surface, signal: signal) }
}

/// The black surface around the camera: a compact row, and the feature's content under it when open.
struct SurfaceView<Content: View>: View {
    let model: SurfaceModel
    let title: String
    let onHover: (Bool) -> Void
    let onClick: () -> Void
    @ViewBuilder let content: (HubPage) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isOpen: Bool { model.mode.isOpen }
    private var shape: NotchShape {
        NotchShape(
            flare: model.layout.flare(isOpen: isOpen),
            bottomRadius: model.layout.bottomRadius(isOpen: isOpen),
            roundsTop: model.surface.housing == nil
        )
    }

    var body: some View {
        ZStack(alignment: .top) {
            if isOpen {
                ZStack(alignment: .top) {
                    page(model.mode.page).id(model.mode.page).transition(Motion.swap)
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
        .offset(model.layout.topInWindow)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
        .environment(\.displayPlace, model.place)
    }

    private func page(_ page: HubPage) -> some View {
        VStack(spacing: 0) {
            header(page == .attention ? model.signal.attention : nil)
                .frame(height: model.layout.rowHeight(isOpen: true))
            content(page)
        }
        .environment(\.appearsActive, true) // the window never takes the keyboard, and buttons in such a window look switched off
    }

    private func header(_ attention: Attention?) -> some View {
        HStack(spacing: 0) { // two equal halves, so that nothing stands behind the camera
            Text(attention?.title ?? title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
                .padding(.leading, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: model.layout.cameraWidth)
            HStack {
                if let detail = attention?.detail {
                    Text(detail)
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                }
                Menu { quitButton } label: { Image(systemName: "ellipsis") }
                    .menuStyle(.button)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .controlSize(.small)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .accessibilityLabel("More")
            }
            .padding(.trailing, 14)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .lineLimit(1)
    }

    private var compactRow: some View {
        CompactRow(signal: model.signal, layout: model.layout)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(model.signal.label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, onClick)
    }

    private var quitButton: some View {
        Button("Quit Notch Hub") { NSApplication.shared.terminate(nil) }
    }
}

/// One symbol and one number, or only a dot, snug around the camera.
private struct CompactRow: View {
    let signal: HubSignal
    let layout: SurfaceLayout

    var body: some View {
        if layout.compact == .dot {
            HStack(spacing: 0) {
                Circle()
                    .fill(.orange)
                    .frame(width: 8, height: 8)
                    .frame(width: SurfaceLayout.sideWidth)
                if layout.cameraWidth > 0 { Color.clear.frame(width: layout.cameraWidth + SurfaceLayout.sideWidth) }
            }
            .transition(Motion.compact)
        } else if let look = signal.state.look {
            HStack(spacing: 0) {
                Image(systemName: look.symbol)
                    .foregroundStyle(look.color)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: signal.state == .waiting) // once, when a session starts to wait
                    .frame(width: SurfaceLayout.sideWidth)
                Color.clear.frame(width: layout.cameraWidth)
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
