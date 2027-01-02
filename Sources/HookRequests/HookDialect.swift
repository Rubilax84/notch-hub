import Core
import Foundation
import Transport

/// How one agent words what it hands to a hook. How it wants to be answered goes with each request.
public protocol HookDialect: Sendable {
    /// What `notch-hook` is told to say of who asks, `nil` for the one whose plugin says nothing.
    var agent: String? { get }
    /// How long the agent can be kept waiting where its hook has not told, `nil` for as long as the card of a permission stands.
    /// Short where its own dialog comes only afterwards.
    var patience: Duration? { get }
    /// `nil` where nobody is to be asked here: the agent goes on as without the hub.
    func read(_ envelope: Envelope) -> HookRequest?
}

/// A request as it is to be shown, why it cannot be answered here, if so, and how the answer is written.
public struct HookRequest: Sendable {
    /// More than this nobody reads through before pressing a button.
    public static let textLimit = 65_536

    public let request: PermissionRequest
    public let obstacle: NoticeReason?
    public let wording: any AnswerWording
    /// Called with an answer that has gone out whole, and with no other.
    public let sent: @Sendable (Answer) -> Void

    /// One that is too long becomes a notice without its text.
    public init(_ request: PermissionRequest, obstacle: NoticeReason?, wording: any AnswerWording = YesOrNo(), sent: @escaping @Sendable (Answer) -> Void = { _ in }) {
        // The card shows the tool and the folder in full as well.
        let texts = [request.tool, request.folder].compactMap(\.self) + request.ask.texts
        let isTooLong = texts.reduce(0) { $0 + $1.utf8.count } > Self.textLimit
        self.request = isTooLong ? request.withoutText : request
        self.obstacle = isTooLong && obstacle != .needsMoreThanYesOrNo && obstacle != .unreadable ? request.ask.obstacleOfLength : obstacle
        self.wording = wording
        self.sent = sent
    }
}

private extension Ask {
    /// All that its card shows.
    var texts: [String] {
        switch self {
        case .leave(let parts): parts.flatMap { [$0.label, $0.text] }
        case .questions(let questions): questions.flatMap { [$0.topic, $0.text] + $0.options.flatMap { [$0.label, $0.detail] } }
        case .plan(let plan): [plan.text, plan.file]
        }
    }

    var obstacleOfLength: NoticeReason { if case .leave = self { .tooLong } else { .needsMoreThanYesOrNo } }
}

private extension PermissionRequest {
    var withoutText: PermissionRequest {
        PermissionRequest(source: source, sessionID: sessionID, agentID: agentID, profile: profile, folder: folder, tool: tool, parts: [])
    }
}
