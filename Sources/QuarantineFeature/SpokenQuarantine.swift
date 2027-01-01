import Quarantine
import SpokenWords

extension Spoken {
    /// Its card and its place in the list are one thing. What it is called and where it was, only the hub shows.
    static let moved = Spoken(.news, of: "quarantine") { SpokenPhrase("envai moved something to quarantine", nil) }
    static let danger = Spoken(.news, of: "quarantine") { SpokenPhrase("envai found something dangerous", nil) }
}

extension StoppedStart {
    var spoken: Spoken {
        Spoken(.needed, of: "start \(id)") { [self] in
            let words = "is waiting for you to let it start", place = SpokenName(projectIn: folder).map { "in \($0.words)" }
            return SpokenPhrase(named: SpokenPhrase("\(SpokenName(agent)?.words ?? "An agent") \(words)", place).named, bare: "An agent \(words).")
        }
    }
}
