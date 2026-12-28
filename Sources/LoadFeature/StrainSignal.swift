import HubStyle
import LoadCore
import NotchShell
import SwiftUI

extension Glance {
    /// The symbol tells the reason. There is no number: one that changes all the time would draw the eye again and again.
    init(_ strain: Strain) {
        self.init(urgency: .warning, symbol: strain.symbol, color: strain.colors[0], words: strain.title, label: strain.title, note: Note(id: strain.name, title: strain.name))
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

    /// Hot is too late: macOS slows the Mac down already.
    var tint: Tint { self == .heat ? .failure : .warning }
    var colors: [Color] { self == .heat ? [Palette.rose, Palette.red] : [Palette.yellow, Palette.orange] }

    /// In place of the tile's name.
    var name: String {
        switch self {
        case .heat: "Mac is too hot"
        case .memory: "Mac lacks memory"
        case .work: "Mac is overloaded"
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
