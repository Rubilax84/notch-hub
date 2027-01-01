import Foundation

/// Says sentences aloud, one at a time. In two steps, because making the sound takes a moment: when it is ready, whoever asked decides once more
/// whether it may still be said.
///
/// To cancel either step, cancel the task that waits for it. A sound half said then fades within a few hundredths of a second, and the call
/// comes back once it is silent.
public protocol Speaking: Sendable {
    /// Makes the sound of an English sentence and keeps it. What was made before and not said is let go.
    func prepare(_ text: String) async throws(SpeechFailure) -> Prepared
    /// Says it, once, and comes back when it has been heard to its end.
    func play(_ prepared: Prepared) async throws(SpeechFailure)
    /// Ends whatever goes on, lets go of all that is held for speaking, and forgets what went wrong: for when the voice is turned off, and for
    /// "Try Again".
    func reset() async
}

/// A sentence that can be said now. Each has an id of its own, also one with the same words.
public struct Prepared: Equatable, Sendable {
    public let id: UUID
    public let length: Duration

    public init(id: UUID = UUID(), length: Duration) { (self.id, self.length) = (id, length) }
}

/// Why a sentence was not said, or not to its end. It is not tried again by itself: by then it may no longer be true.
public enum SpeechFailure: Error, Equatable, Sendable {
    case cancelled
    /// Another one is being made or said.
    case busy
    /// Too long, empty, or with signs that are no words.
    case text
    /// What was prepared is no longer there: it was said already, or has waited too long.
    case gone
    case model(Model)
    /// Nothing to be heard through, or that has changed meanwhile.
    case output
    /// Whoever speaks has broken down, or took too long.
    case breakdown
    /// That happened several times in a row, so nothing more is tried until `reset`.
    case unusable

    public enum Model: Equatable, Sendable { case missing, damaged }
}
