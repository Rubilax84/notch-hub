import HubStyle
import LoadCore
import SwiftUI

/// How each figure and each job looks. The symbol tells what the colour does.
extension Dial.Kind {
    var symbol: String {
        switch self {
        case .processor: "cpu.fill"
        case .heat: "thermometer.medium"
        case .memory: "memorychip.fill"
        case .power: "bolt.fill"
        case .cores(let place): place == 0 ? "hare.fill" : "tortoise.fill"
        case .graphics: "cube.fill"
        case .fan: "fan.fill"
        }
    }

    var colors: [Color] {
        switch self {
        case .processor: [Palette.cyan, Palette.blue]
        case .heat: [Palette.mint, Palette.sky] // cool: yellow and orange say that it is not
        case .memory: [Palette.purple, Palette.pink]
        case .power: [Palette.green, Palette.mint]
        case .cores(let place): place == 0 ? [Palette.sky, Palette.purple] : [Palette.mint, Palette.cyan]
        case .graphics: [Palette.pink, Palette.coral]
        case .fan: [Palette.sky, Palette.cyan]
        }
    }
}

extension Dial {
    /// Its own while all is as usual.
    var colors: [Color] { level.ring ?? kind.colors }
}

extension Job {
    enum Kind {
        /// Works in a project: a build, a test run, an agent.
        case command
        case app
        /// What remains when every job is counted: it has no process of its own.
        case rest
    }

    var kind: Kind { id.process == 0 ? .rest : project == nil ? .app : .command }
}

extension Job.Kind {
    var symbol: String {
        switch self {
        case .command: "hammer.fill"
        case .app: "macwindow"
        case .rest: "apple.logo"
        }
    }

    var colors: [Color] {
        switch self {
        case .command: [Palette.orange, Palette.coral]
        case .app: [Palette.sky, Palette.blue]
        case .rest: [Palette.grey, Color(red: 0.42, green: 0.455, blue: 0.52)]
        }
    }
}

extension LastMinute {
    var wave: [[Wave.Point]] { lines.map { $0.map { Wave.Point(place: $0.place, value: $0.use) } } }
}
