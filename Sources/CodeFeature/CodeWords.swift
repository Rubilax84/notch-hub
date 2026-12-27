import CodeHosts
import Foundation
import SwiftUI

extension CodeState {
    var title: String {
        switch self {
        case .failed: "Build failed"
        case .changesRequested: "Changes requested"
        case .conflict: "Conflict"
        case .reviewAsked: "Review requested"
        case .ready: "Ready to merge"
        case .running: "Building"
        case .passed: "Build passed"
        case .open: "Open"
        case .draft: "Draft"
        case .stopped: "Build stopped"
        case .unknown: "Unknown"
        }
    }

    var symbol: String {
        switch self {
        case .failed: "xmark.circle.fill"
        case .changesRequested: "text.bubble.fill"
        case .conflict: "exclamationmark.triangle.fill"
        case .reviewAsked: "eye.circle.fill"
        case .ready: "checkmark.circle.fill"
        case .running: "ellipsis.circle.fill"
        case .passed: "checkmark.circle"
        case .open: "circle"
        case .draft: "circle.dashed"
        case .stopped: "stop.circle"
        case .unknown: "questionmark.circle"
        }
    }

    /// Orange for what waits for the user, red for what failed, as everywhere in the hub.
    var color: Color {
        switch self {
        case .failed: .red
        case .changesRequested, .conflict, .reviewAsked: .orange
        case .ready: .green
        case .running: .blue
        case .passed, .open, .draft, .stopped, .unknown: .secondary
        }
    }
}

extension CodeRow {
    /// The project and the number. A branch is named above it already.
    func place(withHost: Bool) -> String {
        [withHost ? id.host : nil, item.request == nil ? id.project : "\(id.project) \(id.name)"].compactMap(\.self).joined(separator: " · ")
    }

    func time(at now: Date, locale: Locale = .current) -> String {
        if now.timeIntervalSince(since) < 60 { return "Just now" }
        return Date.AnchoredRelativeFormatStyle(anchor: since, presentation: .numeric, unitsStyle: .abbreviated, locale: locale).format(now)
    }
}

/// Quiet lines for what may be missing, in the order of their names.
struct CodeNotes {
    let lines: [String]

    init(_ troubles: [CodeLogin: CodeTrouble]) {
        lines = troubles.map { login, trouble in
            let name = login.host + (login.profile.map { " (\($0))" } ?? "")
            return switch trouble {
            case .silent: "\(name) does not answer"
            case .refused: "\(name) asks to wait before asking again"
            case .partial: "\(name) told only a part"
            }
        }.sorted()
    }
}
