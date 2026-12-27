import HubStyle
import Limits
import SwiftUI

/// Which colours an agent has. The name always stands beside them.
enum AgentColors {
    private static let known: [String: [Color]] = [
        "Claude": [Palette.coral, Palette.orange], "Codex": [Palette.mint, Palette.green], "Antigravity": [Palette.blue, Palette.cyan],
    ]
    /// For a second login of an agent, and for an agent nobody has thought of yet.
    private static let spare: [[Color]] = [[Palette.lilac, Palette.sky], [Palette.purple, Palette.pink], [Palette.pink, Palette.coral], [Palette.sky, Palette.mint]]

    static func colors(of owner: LimitOwner) -> [Color] {
        if owner.profile == nil, let colors = known[owner.agent] { return colors }
        // Always the same ones for the same name, also after the next start.
        let name = owner.agent + (owner.profile ?? "")
        return spare[name.unicodeScalars.reduce(0) { ($0 + Int($1.value)) % spare.count }]
    }
}
