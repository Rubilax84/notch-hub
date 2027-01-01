import Core
import HubStyle
import CoreGraphics

/// The front card as it is drawn.
public struct CardFace: Identifiable, Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case request(deadline: ContinuousClock.Instant)
        /// The answer is on its way: the same card, with nothing left to press.
        case sending(deadline: ContinuousClock.Instant)
        case notice(NoticeReason)
        /// The answer did not arrive, or may not have.
        case unconfirmed(isCertain: Bool)
    }

    let request: PermissionRequest
    let kind: Kind
    /// The agent waits for a word from here.
    var isAnswerable: Bool { if case .request = kind { true } else { false } }
    public let id: RequestID
    /// `nil` once nothing can be answered.
    var deadline: ContinuousClock.Instant? {
        switch kind {
        case .request(let deadline), .sending(let deadline): deadline
        case .notice, .unconfirmed: nil
        }
    }

    init(id: RequestID, request: PermissionRequest, kind: Kind) {
        self.id = id
        self.request = request
        self.kind = kind
    }

    init(_ card: RequestCard) {
        let kind: Kind = switch card.kind {
        case .answerable(let deadline): .request(deadline: deadline)
        case .notice(let reason): .notice(reason)
        }
        self.init(id: card.id, request: card.request, kind: kind)
    }

    func with(_ kind: Kind) -> CardFace { CardFace(id: id, request: request, kind: kind) }

    /// By its name alone, where there is no doubt of the place.
    var agent: String { request.source.name }
    /// With the computer it asks on, by the name the user has given that.
    var asker: String { request.source.called }
}

/// The words of a card. None of them says that something was allowed: that is not known here.
extension CardFace {
    /// Longer than this they do not fit above the text. The folder is measured in places of a plain sign, for others may be many times as wide.
    static let longestTool = 60, longestFolder: CGFloat = 160
    static let folderSize: CGFloat = 11.5

    private var words: AskWords { AskWords(request.ask, tool: request.tool.flatMap { Self.isFitForTitle($0) ? $0 : nil }) }

    /// In the narrow place beside the camera.
    var heading: String {
        switch kind {
        case .request, .sending: words.heading
        case .notice, .unconfirmed: agent
        }
    }

    /// Said aloud to everyone in the room: that something is asked, never what.
    var announcement: String {
        switch kind {
        case .request, .sending, .notice(.needsMoreThanYesOrNo), .notice(.unreadable), .notice(.tooLong), .notice(.unprovenClient), .notice(.notAllTold):
            "\(asker) \(words.aloud)"
        case .notice(.checkInAgent), .unconfirmed: "Check in \(asker)"
        case .notice(.timeIsUp): "Answer in \(asker)"
        }
    }

    var title: String {
        switch kind {
        case .notice(.needsMoreThanYesOrNo): "\(asker) has a question for you"
        case .notice(.checkInAgent), .unconfirmed: "\(asker) \(words.past)"
        default: "\(asker) \(words.present)"
        }
    }

    /// Where it will run, the whole way to it: the same command does something else in another folder.
    var folder: String? { request.folder.flatMap { SignRows($0, size: Self.folderSize).places <= Self.longestFolder ? $0 : nil } }

    /// All that is to be read before a yes, but for questions and a plan, which are shown in ways of their own. A tool's name or a folder that there is no room for above is a part of it.
    var parts: [PermissionRequest.Part] {
        let tool = request.tool.flatMap { Self.isFitForTitle($0) ? nil : $0 }, folder = folder == nil ? request.folder : nil
        let left = [("tool", tool), ("folder", folder)].compactMap { label, text in text.map { PermissionRequest.Part(label: label, text: $0) } }
        return if case .leave(let parts) = request.ask { left + parts } else { left }
    }

    /// A title is plain text, which can show these characters as they are and no others.
    private static func isFitForTitle(_ tool: String) -> Bool { tool.count <= longestTool && tool.utf8.allSatisfy { (0x21..<0x7F).contains($0) } }

    /// Why there is nothing to allow or deny, `nil` where there is.
    var explanation: String? {
        switch kind {
        case .request, .sending: nil
        case .notice(.needsMoreThanYesOrNo): "It takes more than a yes or a no. Answer in \(asker)."
        case .notice(.unreadable): "Notch Hub cannot make out this request. Answer in \(asker)."
        case .notice(.tooLong): "It is too long to show in full. Read it and answer in \(asker)."
        case .notice(.unprovenClient): "Notch Hub cannot answer this kind of session yet. Answer in \(asker)."
        case .notice(.notAllTold): "\(asker) does not tell Notch Hub all that this would allow. Answer in \(asker)."
        case .notice(.checkInAgent): "The session went on without an answer from here. Check in \(asker)."
        case .notice(.timeIsUp): "The time to answer here is up. Answer in \(asker)."
        case .unconfirmed(isCertain: true): "This request was already over. Check in \(asker)."
        case .unconfirmed(isCertain: false): "The answer may not have arrived. Check in \(asker)."
        }
    }
}
