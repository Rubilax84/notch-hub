import Foundation

/// All that a feature tells the shell about itself.
public struct HubSignal: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case quiet, working, finished, waiting
    }

    public var state: State
    public var count: Int
    /// The same in words, for VoiceOver. Spoken aloud when `attention` begins, so nothing private belongs here.
    public var label: String
    /// Set while something cannot wait: the hub opens for it by itself, on one display.
    public var attention: Attention?

    public init(state: State, count: Int, label: String, attention: Attention? = nil) {
        self.state = state
        self.count = count
        self.label = label
        self.attention = attention
    }
}

/// Something that wants the user now. The feature draws it; the shell opens for it and names it in the top row.
public struct Attention: Equatable, Sendable {
    public var id: UUID
    public var title: String
    /// Beside the title, on the other side of the camera.
    public var detail: String?

    public init(id: UUID, title: String, detail: String? = nil) {
        self.id = id
        self.title = title
        self.detail = detail
    }
}
