import Foundation
import Programs

/// A host's own program, which signs in by itself and passes a question on: `gh api`, `glab api`. What it signs in with stays with it.
public struct HostProgram: Sendable {
    private let program: URL
    private let environment: [String: String]
    /// What it ends with when it finds no login and so asks nothing, where it has a number for that.
    private let signedOutCode: Int32?
    private let limit: Duration

    public init(_ program: URL, environment: [String: String], signedOutCode: Int32? = nil, limit: Duration = .seconds(15)) {
        self.program = program
        self.environment = environment
        self.signedOutCode = signedOutCode
        self.limit = limit
    }

    /// `arguments` are those of its `api`.
    public func ask(_ arguments: [String]) async -> HostReply {
        let call = ProgramCall(program, ["api", "--include"] + arguments, environment: environment, within: limit)
        guard let outcome = await call.outcome() else { return .silent }
        guard let response = HostResponse(outcome.printed) else {
            return outcome.code != nil && outcome.code == signedOutCode ? .signedOut : .silent
        }
        return HostReply(response, now: .now)
    }
}

public enum HostReply: Equatable, Sendable {
    /// `opens`: when it may be asked again, if this was the last question allowed.
    case told(Data, opens: Date?)
    case signedOut
    case refused(until: Date?)
    /// It is there and does not give this.
    case declined
    /// Too slow, out of reach, or in trouble.
    case silent

    init(_ response: HostResponse, now: Date) {
        let opens = response.opens(now: now)
        switch response.status {
        case 200..<300: self = .told(response.body, opens: opens)
        case 401: self = .signedOut
        case 429: self = .refused(until: opens)
        // GitHub says it so as well, and at times only in words.
        case 403 where opens != nil || response.body.range(of: Data("rate limit".utf8)) != nil: self = .refused(until: opens)
        case 400..<500: self = .declined
        default: self = .silent
        }
    }
}
