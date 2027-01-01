/// Whoever tells the user of what happens in another way than by light. It hears all of it, also while the hub does not light up.
@MainActor
public protocol HubAudience: AnyObject {
    /// Each time that something about the hub is different.
    func hear(_ news: HubNews)
    /// The user has opened the overview on a display.
    func opened()
    /// The user has clicked in what is open, be it a card or the overview.
    func clicked()
}

public struct HubNews {
    /// What has just come to be so, as `Novelty` finds. Whether what wants attention is new, its id tells.
    public let new: [Happening]
    /// All that is so now.
    public let signal: HubSignal
    /// The user has the overview open somewhere, and so sees it. A card that has opened by itself is not that.
    public let isSeen: Bool
}
