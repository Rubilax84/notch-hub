import PhoneWords

/// One thing that is so and may be told, from when it came until it is over. `Watch` says when.
struct Item: Equatable {
    typealias Instant = SuspendingClock.Instant

    /// What a host leaves out of an answer and has again within this time is the same. So long `Novelty` of `NotchShell` remembers it, and does not call it
    /// new: known here by its number alone, for nothing here knows the hub.
    static let returns = Duration.seconds(600)

    let about: String
    let came: Instant
    private(set) var fact: PhoneFact
    /// `nil` while the list does not tell.
    private(set) var began: Double?
    /// When to look whether the user is away.
    var look: Instant
    /// It was told, or never will be. Kept for as long as it is so, or it would be taken for a new one.
    var isDone: Bool
    /// Since when it is missing, and so cannot be told. `nil` while it is there.
    private(set) var gone: Instant?

    init(_ notice: Notice, at now: Instant, look: Instant, isDone: Bool) { (about, came, fact, self.look, self.isDone) = (notice.about, now, notice.fact, look, isDone) }

    var why: PhoneFact.Why? { if case .agent(_, .failed(let why)) = fact.thing { why } else { nil } }
    /// When a review was asked for, where the host tells: asked for again it is another one.
    var asked: Double? { fact.thing == .review ? began : nil }

    func isOf(_ notice: Notice) -> Bool { about == notice.about && fact.waits == notice.fact.waits }

    /// What becomes of it now, `nil` once it is over. A build or a review may only be missing for a while, and nobody would call it new after that. If it is
    /// new all the same, it was otherwise in between.
    func following(_ all: [Notice], new: [Notice], at now: Instant) -> Item? {
        let isMissing = !all.contains(where: isOf)
        if isMissing ? !fact.isOfCode : isAnother(in: all) { return nil }
        guard let since = gone ?? (isMissing ? now : nil) else { return self }
        if now - since >= Self.returns || new.contains(where: isOf) { return nil }
        var item = self
        item.gone = isMissing ? since : nil
        return item
    }

    /// The list tells of another one. A card has come a moment before the list, and says nothing of that.
    private func isAnother(in all: [Notice]) -> Bool {
        let times = all.filter(isOf).compactMap(\.began)
        guard let began, !times.isEmpty else { return false }
        return !times.contains { Told.isSame($0, began) }
    }

    /// What is known of it by now. Tells whether that is the first word of when it began.
    mutating func learn(from all: [Notice]) -> Bool {
        let heard = all.filter(isOf)
        // The card that said what it waits with may be gone before it is told, while the agent still waits with the same.
        fact = (heard.first { !$0.fact.isBare }?.fact ?? fact).titled(asIn: heard.map(\.fact) + [fact])
        guard began == nil, let first = heard.compactMap(\.began).first else { return false }
        began = first
        return true
    }
}
