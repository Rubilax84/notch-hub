import CodeHosts
import Foundation

extension CodeState {
    var title: String {
        switch self {
        case .failed: "Build failed"
        case .changesRequested: "Changes requested"
        case .conflict: "Conflict"
        case .reviewAsked: "Review requested"
        case .ready: "Ready to merge"
        case .running: "Building"
        case .inReview: "In review"
        case .passed: "Build passed"
        case .open: "Open"
        case .draft: "Draft"
        case .stopped: "Build stopped"
        case .waitsForJob: "Waits for a manual job"
        case .unknown: "No result"
        }
    }
}

extension CodeGroup.Kind {
    /// Over its rows on the page.
    var title: String {
        switch self {
        case .broken: "Needs fixing"
        case .asked: "Waiting for your review"
        case .ready: "Ready to merge"
        case .running: "Building now"
        case .rest: "Everything else"
        }
    }
}

extension CodeStatus {
    /// How long it has been so, and where nobody tells that, how long ago anything changed, named as such.
    func time(at now: Date, locale: Locale = .current) -> String {
        let isNow = now.timeIntervalSince(latest) < 60
        let ago = Date.AnchoredRelativeFormatStyle(anchor: latest, presentation: .numeric, unitsStyle: .abbreviated, locale: locale).format(now)
        return began == nil ? "Updated \(isNow ? "just now" : ago)" : isNow ? "Just now" : ago
    }
}

extension CodeRow {
    /// The project and the number. A branch is named above it already.
    func place(withHost: Bool) -> String {
        [withHost ? id.host : nil, item.request == nil ? id.project : "\(id.project) \(id.name)"].compactMap(\.self).joined(separator: " · ")
    }

    /// Where there is little room: the project without the groups it is in.
    var shortPlace: String {
        let project = id.project.split(separator: "/").last.map(String.init) ?? id.project
        return item.request == nil ? project : "\(project) \(id.name)"
    }

    /// All of it, for VoiceOver.
    func spoken(withHost: Bool, at now: Date, locale: Locale = .current) -> String {
        [item.title, status.state.title, place(withHost: withHost), status.time(at: now, locale: locale)].joined(separator: ", ")
    }
}

/// Quiet lines for what may be missing, in the order of their names.
struct CodeNotes {
    static let symbol = "exclamationmark.triangle"
    let lines: [String]

    init(_ troubles: [CodeLogin: CodeTrouble]) {
        lines = troubles.map { login, trouble in
            let name = login.host + (login.profile.map { " (\($0))" } ?? "")
            return switch trouble {
            case .silent: "\(name) does not answer"
            case .refused: "\(name) asks to wait before asking again"
            case .partial, .neverWhole: "\(name) told only a part"
            case .signedOut: "\(name): signed out"
            }
        }.sorted()
    }
}
