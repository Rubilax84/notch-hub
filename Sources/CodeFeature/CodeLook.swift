import CodeHosts
import HubStyle
import SwiftUI

/// What a state is about has its colour: a tile, a badge and a word of one kind look alike.
extension CodeGroup.Kind {
    /// Of words and of the closed notch.
    var color: Color {
        switch self {
        case .broken: Palette.rose
        case .asked: Palette.lilac
        case .ready: Palette.green
        case .running: Palette.sky
        case .rest: Palette.grey
        }
    }

    /// Of the plate under the symbol.
    var plate: [Color] {
        switch self {
        case .broken: [Color(red: 1, green: 0.44, blue: 0.44), Color(red: 0.886, green: 0.184, blue: 0.247)]
        case .asked: [Palette.purple, Color(red: 0.48, green: 0.28, blue: 0.9)]
        case .ready: [Color(red: 0.36, green: 0.9, blue: 0.58), Color(red: 0.12, green: 0.7, blue: 0.34)]
        case .running: [Color(red: 0.345, green: 0.66, blue: 1), Color(red: 0.14, green: 0.4, blue: 0.96)]
        case .rest: [Color(red: 0.6, green: 0.64, blue: 0.7), Color(red: 0.42, green: 0.455, blue: 0.52)]
        }
    }

    var tint: Tint {
        switch self {
        case .broken: .failure
        case .asked: Tint(Palette.purple, Palette.blue)
        case .ready: Tint(Palette.green, Palette.mint, strength: 0.24)
        case .running: Tint(Palette.blue, Palette.cyan)
        case .rest: Tint(Palette.grey, Palette.grey, strength: 0.16)
        }
    }

    /// Its heading says already how each of its rows stands.
    var saysItAll: Bool { CodeState.allCases.count { $0.kind == self } == 1 }

    /// Of the heading and of the figure on the tile.
    var symbol: String {
        switch self {
        case .broken: "wrench.and.screwdriver.fill"
        case .asked: "eye.fill"
        case .ready: "arrow.triangle.merge"
        case .running: "hammer.fill"
        case .rest: "tray.full.fill"
        }
    }
}

extension CodeState {
    /// Stands on a plate in the colour of its kind, and tells apart what that does not.
    var symbol: String {
        switch self {
        case .failed: "xmark"
        case .changesRequested: "text.bubble.fill"
        case .conflict: "exclamationmark.triangle.fill"
        case .reviewAsked: "eye.fill"
        case .ready: "arrow.triangle.merge"
        case .running: "hammer.fill"
        case .inReview: "person.2.fill"
        case .passed: "checkmark"
        case .open: "arrow.triangle.pull"
        case .draft: "pencil"
        case .stopped: "stop.fill"
        case .waitsForJob: "pause.fill"
        case .unknown: "questionmark"
        }
    }
}

extension CodeStatus {
    /// In the colour of the group that it stands in.
    @MainActor
    func badge(in kind: CodeGroup.Kind, size: CGFloat = 24) -> Badge { Badge(state.symbol, kind.plate, size: size) }
}
