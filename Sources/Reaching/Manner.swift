import PhoneWords

/// In which manner a thing is told.
extension PhoneFact {
    /// Somebody has to come for it, so whoever goes away while it waits is told too. All else is told only to who was away when it came.
    var waits: Bool {
        switch thing {
        case .agent(_, .waits), .start: true
        case .agent(_, .failed), .agent(_, .test), .build, .review: false
        }
    }

    /// Of a host of code. There may be many of these, and the messages of a day are for the agents first.
    var isOfCode: Bool { thing == .build || thing == .review }

    /// All that is known is that an agent waits.
    var isBare: Bool { if case .agent(_, .waits(nil)) = thing { true } else { false } }

    /// Of several the one with the least speaks for all.
    var place: Int {
        switch thing {
        case .agent(_, .waits): 0
        case .start: 1
        case .agent(_, .failed), .agent(_, .test): 2
        case .build: 3
        case .review: 4
        }
    }
}
