import HubStyle
import SwiftUI

/// How a card looks at first sight: as a session that waits, or as something to check.
struct CardLook {
    let symbol: String
    let plate: [Color]
    let tint: Tint

    static let asks = CardLook(symbol: SessionRow.Status.waiting.symbol, plate: SessionRow.Status.waiting.plate, tint: .waiting)
    static let check = CardLook(symbol: "exclamationmark", plate: [Palette.yellow, Palette.orange], tint: .warning)
}

extension CardFace {
    var look: CardLook {
        switch kind {
        case .request, .sending: .asks
        case .notice(let reason): reason == .checkInAgent ? .check : .asks
        case .unconfirmed: .check
        }
    }
}
