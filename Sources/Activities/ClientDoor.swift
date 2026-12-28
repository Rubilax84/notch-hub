/// What a program asks of the hub.
public enum ClientMessage: Equatable, Sendable {
    /// Begins an activity, or takes the place of the one with its id. Without another message it is gone after `lifetime`.
    case show(Activity, lifetime: Duration)
    case end(id: String)
    /// Is answered once a button of the activity is pressed, or the activity is over.
    case awaitPress(id: String)
}

/// What it is told.
public enum ClientReply: Equatable, Sendable {
    public enum Refusal: String, Sendable { case notAllowed, tooMany, tooOften, notUnderstood }

    case shown
    case ended
    case pressed(String)
    /// The user has not said yet whether they want to see this program. It may go on as if it were shown.
    case asked
    case refused(Refusal)
}

/// Where programs come in.
public protocol ClientDoor: Sendable {
    /// Until it is cancelled. Ends at once when it cannot be opened.
    func serve(_ answer: @escaping @Sendable (Client, ClientMessage) async -> ClientReply) async
}

/// What the user has said about each program.
@MainActor
public protocol ClientChoices: AnyObject {
    /// `nil`: not asked yet.
    func isAllowed(_ client: Client) -> Bool?
    func set(_ client: Client, isAllowed: Bool)
}
