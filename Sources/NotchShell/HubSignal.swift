/// All that a feature tells the shell about itself.
public struct HubSignal: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case quiet, working, finished, waiting
    }

    public var state: State
    public var count: Int
    /// The same in words, for VoiceOver.
    public var label: String

    public init(state: State, count: Int, label: String) {
        self.state = state
        self.count = count
        self.label = label
    }
}
