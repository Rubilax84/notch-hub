import LoadCore
import NotchShell
import SwiftUI

extension Glance {
    /// The symbol tells the reason. There is no number: one that changes all the time would draw the eye again and again.
    init(_ strain: Strain) {
        self.init(urgency: .warning, symbol: strain.symbol, color: .yellow, label: strain.title)
    }
}

extension Strain {
    var symbol: String {
        switch self {
        case .heat: "thermometer.high"
        case .memory: "memorychip.fill"
        case .work: "cpu.fill"
        }
    }

    var title: String {
        switch self {
        case .heat: "The Mac is hot and slows down"
        case .memory: "The Mac is short of memory"
        case .work: "The Mac has too much to do"
        }
    }
}
