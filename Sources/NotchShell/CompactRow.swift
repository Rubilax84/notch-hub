import SwiftUI

/// The closed surface: a glance, or only a dot, snug around the camera.
struct CompactRow: View {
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
        } else if let glance = signal.glance {
            HStack(spacing: 0) {
                Image(systemName: glance.symbol)
                    .foregroundStyle(glance.color.gradient)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: glance.urgency == .waiting) // once, when something starts to wait
                    .frame(width: SurfaceLayout.sideWidth)
                Color.clear.frame(width: layout.cameraWidth)
                Text(glance.text ?? "")
                    .fontDesign(.rounded)
                    .monospacedDigit()
                    .foregroundStyle(glance.color)
                    .contentTransition(.numericText())
                    .frame(width: SurfaceLayout.sideWidth)
            }
            .font(.system(.callout, weight: .bold))
            .lineLimit(1)
            .transition(Motion.compact)
        } else {
            Color.clear
        }
    }
}
