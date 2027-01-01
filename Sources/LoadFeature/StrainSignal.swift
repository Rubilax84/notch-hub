import HubStyle
import LoadCore
import NotchShell
import SpokenWords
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
    init(_ strain: Strain, spoken: Spoken? = nil) {
        self.init(strain.name, strain.isTooLate ? .failure : .warning, strain.isTooLate ? Palette.red : Palette.yellow, spoken: spoken)
    }
}

extension Strain {
    var symbol: String {
        switch self {
        case .heat: "thermometer.high"
        case .memory, .memoryOut: "memorychip.fill"
        case .work: "cpu.fill"
        }
    }

    /// macOS slows the Mac down already, or ends programs.
    var isTooLate: Bool { level == .extreme }
    var tint: Tint { isTooLate ? .failure : .warning }
    var colors: [Color] { isTooLate ? [Palette.rose, Palette.red] : [Palette.yellow, Palette.orange] }

    var isOfMemory: Bool { self == .memory || self == .memoryOut }

    /// In place of the tile's name.
    var name: String {
        switch self {
        case .heat: "Mac is too hot"
        case .memoryOut: "Mac memory full"
        case .memory: "Mac memory low"
        case .work: "Mac is overloaded"
        }
    }

    /// For the closed notch.
    var words: (what: String, state: String) {
        switch self {
        case .heat: ("Mac", "Too hot")
        case .memoryOut: ("Mac memory", "Full")
        case .memory: ("Mac memory", "Low")
        case .work: ("Mac", "Overloaded")
        }
    }

    var title: String {
        switch self {
        case .heat: "The Mac is hot and slows down"
        case .memoryOut: "The Mac is out of memory"
        case .memory: "The Mac is low on memory"
        case .work: "The Mac has too much to do"
        }
    }

    /// Under the title on the page: what it means, or what helps.
    var meaning: String {
        switch self {
        case .heat: "macOS holds it back until it cools down"
        case .memory, .memoryOut: "Close something you do not need"
        case .work: "More is waiting than the processor can do"
        }
    }
}
