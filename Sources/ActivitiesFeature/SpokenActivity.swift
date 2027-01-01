import Activities
import SpokenWords

extension Spoken {
    /// Without its name: the user has not said yet that it may show anything.
    static let newcomer = Spoken(.news) { SpokenPhrase("A new program wants to show something", nil) }
}

extension ActivityBoard.Entry {
    /// By the name of the program alone: a title is its own words. `nil` while it goes on.
    var spoken: Spoken? {
        let topic: Spoken.Topic
        switch activity.state {
        case .waiting: topic = .needed
        case .failed: topic = .failed
        case .finished: topic = .done
        case .working: return nil
        }
        return Spoken(topic) { [self] in
            func says(_ name: String?) -> String {
                switch activity.state {
                case .failed: "Something went wrong in \(name ?? "a program")."
                case .waiting, .working: "\(name ?? "A program") is waiting for you."
                case .finished: "\(name ?? "A program") is done."
                }
            }
            return SpokenPhrase(named: says(SpokenName(client.name)?.words), bare: says(nil))
        }
    }
}
