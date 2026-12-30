import SwiftUI

/// How a connection is, at a glance, as a small light before the words that say it in full. As in System Settings, under Network.
enum ConnectionLight: Equatable {
    case off, underWay, good
    /// It works only in part, or not before the user has done something.
    case attention
    case broken

    var color: Color {
        switch self {
        case .off, .underWay: .secondary
        case .good: .green
        case .attention: .yellow
        case .broken: .red
        }
    }
}
