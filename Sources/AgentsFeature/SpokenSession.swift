import Core
import Foundation
import HubKit
import SpokenWords

extension Spoken.Crowd {
    static let waiting = Spoken.Crowd(one: "agent needs you", many: "agents need you")
    static let stopped = Spoken.Crowd(one: "agent has stopped", many: "agents have stopped")
    static let done = Spoken.Crowd(one: "agent is done", many: "agents are done")
}

extension SessionID {
    /// The session in which an agent waits, whether its card or the list tells of it.
    var spokenSubject: String { "\(source.key) \(value)" }
}

extension AgentSource {
    /// More than this is no name by which anybody finds their way.
    private static let longestPlace = 30

    /// "in shop on build vm", with what of it may be said. The computer only where the name of the project leaves room for it.
    func spokenPlace(of folder: String?) -> String? {
        let project = folder.flatMap(SpokenName.init(projectIn:))?.words, computer = computer.flatMap { SpokenName($0) }?.words
        let hasRoom = (project?.count ?? 0) + (computer?.count ?? 0) <= Self.longestPlace
        let parts = [project.map { "in \($0)" }, hasRoom ? computer.map { "on \($0)" } : nil].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}

extension SessionRow {
    /// `nil` while there is nothing to tell of it.
    var spoken: Spoken? {
        switch status {
        case .waiting: Spoken(.needed, of: session.id.spokenSubject, crowd: .waiting) { [self] in phrase("needs you") }
        // It asks something of its own, which no card tells.
        case .asking: Spoken(.needed, crowd: .waiting) { [self] in phrase("has a question") }
        case .stopped: Spoken(.failed, crowd: .stopped) { [self] in stopped(at: .now) }
        case .finished: Spoken(.done, crowd: .done) { [self] in phrase("is done") }
        case .working, .background, .idle, .unknown: nil
        }
    }

    func stopped(at now: Date, timeZone: TimeZone = .current) -> SpokenPhrase {
        if let limitEnds {
            return phrase("has reached its limit", then: limitEnds.spokenAhead(of: now, timeZone: timeZone).map { "It starts over \($0)." })
        }
        return switch finished?.cause {
        case .tooManyRequests: phrase("has stopped", then: "It has reached a limit.")
        case .billing: phrase("has stopped", then: "There is a problem with billing.")
        case .signIn: phrase("has stopped", then: "You need to sign in again.")
        case .interrupted: phrase("has stopped", then: "It was interrupted.")
        case .other, nil: phrase("has stopped with an error")
        }
    }

    private func phrase(_ words: String, then more: String? = nil) -> SpokenPhrase {
        SpokenPhrase("\(session.id.source.name) \(words)", session.id.source.spokenPlace(of: session.folder.path(percentEncoded: false)), then: more)
    }
}
