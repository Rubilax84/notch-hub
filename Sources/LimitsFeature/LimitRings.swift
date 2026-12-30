import HubStyle
import Limits
import SwiftUI

/// Two rings for one owner: outside the week, inside the short window. Only a ring that is near its end changes its colour, and glows as those of the Mac do.
struct LimitRings: View {
    let owner: LimitOwner
    /// `nil` for one that has given no figure: its rings are empty.
    let line: LimitLine?
    let size: CGFloat

    var body: some View {
        let colors = AgentColors.colors(of: owner)
        ZStack {
            Ring(line?.long?.share, line?.long?.warning ?? colors, width: size * 0.12, halo: line?.long?.warning?.first)
            Ring(line?.short?.share, line?.short?.warning ?? [colors[1].opacity(0.8)], width: size * 0.1, halo: line?.short?.warning?.first)
                .frame(width: size * 0.63, height: size * 0.63)
        }
        .frame(width: size, height: size)
    }
}
