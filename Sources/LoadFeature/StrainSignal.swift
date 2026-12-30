import HubStyle
import LoadCore
import NotchShell
import SwiftUI

extension Glance {
    /// The symbol tells the reason. There is no number: one that changes all the time would draw the eye again and again.
    init(_ strain: Strain) {
        let words = strain.words
        self.init(
            urgency: .warning, symbol: strain.symbol, color: strain.colors[0], words: strain.title, label: strain.title,
            note: Note(id: strain.name, title: words.what, state: words.state, color: strain.colors[0])
        )
    }
}

extension Happening {
    init(_ strain: Strain) { self.init(strain.name, strain == .heat ? .failure : .warning, strain == .heat ? Palette.red : Palette.yellow) }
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
        case .memory: "Mac memory low"
        case .work: "Mac is overloaded"
        }
    }

    /// For the closed notch.
    var words: (what: String, state: String) {
        switch self {
        case .heat: ("Mac", "Too hot")
        case .memory: ("Mac memory", "Low")
        case .work: ("Mac", "Overloaded")
        }
    }

    var title: String {
        switch self {
        case .heat: "The Mac is hot and slows down"
        case .memory: "The Mac is low on memory"
        case .work: "The Mac has too much to do"
        }
    }

    /// Under the title on the page: what it means, or what helps.
    var meaning: String {
        switch self {
        case .heat: "macOS holds it back until it cools down"
        case .memory: "Close something you do not need"
        case .work: "More is waiting than the processor can do"
        }
    }
}
