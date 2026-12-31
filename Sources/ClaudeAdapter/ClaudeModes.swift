import Core
import Foundation
import HookRequests
import Synchronization

/// How a session of Claude worked when its hook last told of it. `mode` is `nil` for one that is not offered here.
public struct ModeSeen: Equatable, Sendable {
    public let session: SessionID
    public let mode: WorkMode?

    public init(session: SessionID, mode: WorkMode?) { (self.session, self.mode) = (session, mode) }

    /// What the hook has left of it, here (`Sources/ClaudeHook/ModeWord.swift`) and on a server (`helper/src/mode.rs`). `nil` for anything else.
    public init?(claude message: Data, of source: AgentSource = .claude) {
        guard let fields = JSONValue(parsing: message)?.object, let session = fields["worked_in"]?.string, let word = fields["mode"]?.string else { return nil }
        self.init(session: SessionID(source: source, value: session), mode: WorkMode(claude: word))
    }
}

extension WorkMode {
    /// By Claude's own word. The modes that ask for nothing at all are not offered from here, nor those nobody knows.
    init?(claude word: String) {
        guard let mode = Self.allCases.first(where: { $0.claudeWord == word }) else { return nil }
        self = mode
    }

    /// As a hook is told it, and tells it.
    var claudeWord: String {
        switch self {
        case .manual: "default"
        case .auto: "auto"
        case .acceptEdits: "acceptEdits"
        }
    }
}

/// The last mode of each session that is no planning, since the hook of a plan is told only that Claude plans. It is kept in memory only.
public final class ClaudeModes: Sendable {
    static let most = 256

    /// The latest at the end.
    private let seen = Mutex<[ModeSeen]>([])

    public init() {}

    public func tell(_ latest: ModeSeen) {
        seen.withLock {
            $0.removeAll { $0.session == latest.session }
            $0.append(latest)
            if $0.count > Self.most { $0.removeFirst() }
        }
    }

    func last(of session: SessionID) -> ModeSeen? { seen.withLock { $0.last { $0.session == session } } }

    /// Nobody hears any more how they go on there.
    public func forget(_ source: AgentSource) { seen.withLock { $0.removeAll { $0.session.source == source } } }
}
