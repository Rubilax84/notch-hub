import Foundation

/// When each login is to be asked again.
public struct CodePace: Sendable {
    /// While somebody looks, while a build runs, and at the least between two askings of any kind.
    static let near: TimeInterval = 60
    static let far: TimeInterval = 5 * 60
    /// Where nobody is signed in. To find that out starts a program too.
    public static let absent: TimeInterval = 60 * 60
    /// For one that refuses and does not say how long.
    static let blind: TimeInterval = 15 * 60

    private struct Turn {
        let asked: Date
        var rest = CodePace.far
        var opens: Date?
        var isWanted = false
    }

    private var turns: [CodeLogin: Turn] = [:]

    public init() {}

    public mutating func begin(_ login: CodeLogin, at now: Date) { turns[login] = Turn(asked: now) }

    /// `isRunning`: something the user waits for is being built there.
    public mutating func hear(_ answer: CodeAnswer, from login: CodeLogin, isRunning: Bool, at now: Date) {
        switch answer {
        case .told(let report):
            turns[login]?.rest = isRunning ? Self.near : Self.far
            if let refusal = report.refusal { hold(login, until: refusal.until, at: now) }
        case .silent: turns[login]?.rest = Self.far
        case .signedOut: turns[login]?.rest = Self.absent
        case .refused(let until): hold(login, until: until, at: now)
        }
    }

    private mutating func hold(_ login: CodeLogin, until: Date?, at now: Date) {
        turns[login]?.opens = max(until ?? now + Self.blind, now + Self.near)
    }

    /// All are asked as soon as may be.
    public mutating func want() { for login in turns.keys { turns[login]?.isWanted = true } }

    /// A refusal stands whoever looks.
    public func due(_ login: CodeLogin, isWatched: Bool, at now: Date) -> Date {
        guard let turn = turns[login], turn.asked <= now else { return now } // or the clock was set back
        return turn.opens ?? turn.asked + (isWatched || turn.isWanted ? min(turn.rest, Self.near) : turn.rest)
    }
}
