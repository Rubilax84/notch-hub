import Core
import Foundation
import Transport

/// How one agent words what it hands to a hook, and what it wants to hear back.
public protocol HookDialect: Sendable {
    /// What `notch-hook` is told to say of who asks, `nil` for the one whose plugin says nothing.
    var agent: String? { get }
    /// How long the agent can be kept waiting, `nil` for as long as a card stands. Short where its own dialog comes only afterwards.
    var patience: Duration? { get }
    func read(_ envelope: Envelope) -> HookRequest
    func answer(_ decision: Decision) -> Data
}

extension HookDialect {
    public func answer(_ decision: Decision) -> Data { HookAnswer.bytes(for: decision) }
}

/// A request as it is to be shown, and why it cannot be answered here, if so.
public struct HookRequest: Sendable {
    /// More than this nobody reads through before pressing a button.
    public static let textLimit = 65_536

    public let request: PermissionRequest
    public let obstacle: NoticeReason?

    /// One that is too long becomes a notice without its text.
    public init(_ request: PermissionRequest, obstacle: NoticeReason?) {
        // The card shows the tool and the folder in full as well.
        let texts = [request.tool, request.folder].compactMap(\.self) + request.parts.flatMap { [$0.label, $0.text] }
        let isTooLong = texts.reduce(0) { $0 + $1.utf8.count } > Self.textLimit
        self.request = isTooLong ? request.withoutParts : request
        self.obstacle = isTooLong && obstacle != .needsMoreThanYesOrNo && obstacle != .unreadable ? .tooLong : obstacle
    }
}

private extension PermissionRequest {
    var withoutParts: PermissionRequest {
        PermissionRequest(source: source, sessionID: sessionID, agentID: agentID, profile: profile, folder: folder, tool: tool, parts: [])
    }
}
