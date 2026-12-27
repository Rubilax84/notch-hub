import HubStyle
import Limits
import SwiftUI

/// Two rings for one owner: outside the week, inside the short window. Only a ring that is near its end changes its colour.
struct LimitRings: View {
    let line: LimitLine
    let size: CGFloat

    var body: some View {
        let colors = AgentColors.colors(of: line.owner)
        ZStack {
            Ring(line.long?.share, line.long?.warning ?? colors, width: size * 0.12)
            Ring(line.short?.share, line.short?.warning ?? [colors[1].opacity(0.8)], width: size * 0.1)
                .frame(width: size * 0.67, height: size * 0.67)
        }
        .frame(width: size, height: size)
    }
}
