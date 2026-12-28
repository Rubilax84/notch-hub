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
                if layout.cameraWidth > 0 {
                    symbol(glance).frame(width: SurfaceLayout.sideWidth)
                    Color.clear.frame(width: layout.cameraWidth)
                    text(glance.text, glance.color)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 3) // three figures would touch the edge
                        .frame(width: SurfaceLayout.sideWidth)
                } else {
                    symbol(glance).frame(width: SurfaceLayout.capsuleSymbolWidth)
                    if layout.wordsWidth > 0 {
                        text(glance.inCapsule, glance.color)
                            .truncationMode(.middle)
                            .frame(width: layout.wordsWidth)
                            .padding(.leading, SurfaceLayout.capsuleGapToWords)
                    }
                }
            }
            .font(.system(.callout, weight: .bold))
            .lineLimit(1)
            .transition(Motion.compact)
        } else {
            Color.clear
        }
    }

    private func symbol(_ glance: Glance) -> some View {
        Image(systemName: glance.symbol)
            .foregroundStyle(glance.color.gradient)
            .contentTransition(.symbolEffect(.replace))
            .symbolEffect(.bounce, value: glance.urgency == .waiting) // once, when something starts to wait
    }

    private func text(_ text: String?, _ color: Color) -> some View {
        Text(text ?? "")
            .fontDesign(.rounded)
            .monospacedDigit()
            .foregroundStyle(color)
            .contentTransition(.identity)
    }
}
