import Foundation

/// The id of the connection a request came by. Two requests with the same words still differ in it.
public struct RequestID: Hashable, Sendable {
    public let value: UUID
    public init(_ value: UUID = UUID()) { self.value = value }
}

/// What an agent asks leave for, as it is to be shown. What the source could not tell is `nil`.
public struct PermissionRequest: Equatable, Sendable {
    /// One piece of what will run. An invisible character stands in `text` as a visible one.
    public struct Part: Equatable, Sendable {
        public let label: String
        public let text: String

        public init(label: String, text: String) {
            self.label = label
            self.text = text
        }
    }

    public let source: AgentSource
    /// The source's own id of the session.
    public let sessionID: String?
    /// Set when a helper of the session asks, not the session itself.
    public let agentID: String?
    /// The login the session belongs to, `nil` for the usual one.
    public let profile: String?
    public let folder: String?
    public let tool: String?
    /// Together they are all that will run. The first is the main one. Empty when it cannot be shown in full.
    public let parts: [Part]

    public init(
        source: AgentSource, sessionID: String?, agentID: String? = nil, profile: String? = nil,
        folder: String?, tool: String?, parts: [Part]
    ) {
        self.source = source
        self.sessionID = sessionID
        self.agentID = agentID
        self.profile = profile
        self.folder = folder
        self.tool = tool
        self.parts = parts
    }

    public var session: SessionID? { sessionID.map { SessionID(source: source, value: $0) } }
}

public enum Decision: Equatable, Sendable { case allow, deny }

/// What became of an answer. Never "allowed": a write does not prove that the agent applied it.
public enum Delivery: Equatable, Sendable {
    case sent
    /// Nothing was sent: the request was over.
    case gone
    /// A part may have been sent.
    case uncertain
}

/// The way back to the one who asked. One for each request, used at most once.
public protocol ReplyChannel: Sendable {
    func send(_ decision: Decision) async -> Delivery
    /// Lets the asker go without an answer. Does nothing once the request is over.
    func release()
}

/// Why a request can only be answered in the agent's own window.
public enum NoticeReason: Equatable, Sendable {
    /// It wants a choice or a text, not a yes or a no.
    case needsMoreThanYesOrNo
    /// The source could not make out what is asked.
    case unreadable
    /// Too long to be shown in full.
    case tooLong
    /// Answering has not been proven safe with this kind of client.
    case unprovenClient
    /// The source is known to leave out a part of what would be allowed.
    case notAllTold
    /// The session went on without us: the answer may have been given there.
    case checkInAgent
}

public struct IncomingRequest: Sendable {
    public let id: RequestID
    public let request: PermissionRequest
    /// Set when the request must not be answered here.
    public let obstacle: NoticeReason?
    public let arrived: Date
    /// The longest the asker can be kept waiting, `nil` for as long as any.
    public let patience: Duration?
    public let reply: any ReplyChannel

    public init(id: RequestID, request: PermissionRequest, obstacle: NoticeReason? = nil, arrived: Date = .now, patience: Duration? = nil, reply: any ReplyChannel) {
        self.id = id
        self.request = request
        self.obstacle = obstacle
        self.arrived = arrived
        self.patience = patience
        self.reply = reply
    }
}

public enum RequestEvent: Sendable {
    case arrived(IncomingRequest)
    /// The asker has left. Always after its `arrived`.
    case closed(RequestID)
}

/// Where requests come from.
public protocol RequestSource: Sendable {
    func events() -> AsyncStream<RequestEvent>
}
