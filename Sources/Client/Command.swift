import Foundation

/// What was asked for on the command line, as a message to the hub. The hub checks what it says; here only its form is checked.
struct Command: Equatable {
    static let help = """
        notch-hub: shows in the notch what a script is doing. Without Notch Hub it does nothing and ends well.

          notch-hub show --from NAME --id ID --title TEXT [--detail TEXT] [--state working|waiting|finished|failed]
                         [--progress 0.4] [--value "Left=12 min"]... [--button "stop=Stop"]... [--symbol hammer] [--ttl SECONDS]
          notch-hub wait --from NAME --id ID [--timeout SECONDS]   waits for a button and prints its id
          notch-hub end  --from NAME --id ID

        What is shown is gone after --ttl seconds, 60 unless said, or 3600 at most; show it again before that.
        """

    struct Wrong: Error, Equatable { let text: String }

    let message: Data
    /// How long the answer may take.
    var patience = Duration.seconds(2)
    /// It wants a button and nothing else.
    var wantsPress = false

    init(_ words: [String]) throws {
        guard let verb = words.first, ["show", "wait", "end"].contains(verb) else { throw Wrong(text: "show, wait or end?") }
        let single = ["show": ["from", "id", "title", "detail", "state", "progress", "symbol", "ttl"], "wait": ["from", "id", "timeout"], "end": ["from", "id"]][verb]!
        let lists = verb == "show" ? ["value": "values", "button": "buttons"] : [:]
        var given: [String: String] = [:], pairs: [String: [[String]]] = [:]
        var rest = words.dropFirst()
        while let option = rest.popFirst() {
            let name = String(option.dropFirst(2))
            guard option.hasPrefix("--"), single.contains(name) || lists[name] != nil else { throw Wrong(text: "\(option) is not known") }
            guard let text = rest.popFirst() else { throw Wrong(text: "\(option) needs a value") }
            if let list = lists[name] {
                let parts = text.split(separator: "=", maxSplits: 1).map(String.init)
                guard parts.count == 2 else { throw Wrong(text: "\(option) is written name=text") }
                pairs[list, default: []].append(parts)
            } else {
                given[name] = text
            }
        }
        for needed in ["from", "id"] + (verb == "show" ? ["title"] : []) where given[needed] == nil { throw Wrong(text: "--\(needed) is missing") }

        var all: [String: Any] = ["version": 1, "from": given["from"]!]
        switch verb {
        case "show":
            var shown: [String: Any] = pairs
            for (name, text) in given where name != "from" { shown[name] = try ["progress", "ttl"].contains(name) ? Self.number(text, for: name) : text }
            all["show"] = shown
        case "wait":
            all["wait"] = given["id"]!
            patience = .seconds(try given["timeout"].map { min(max(try Self.number($0, for: "timeout"), 0), 86_400) } ?? 3600)
            wantsPress = true
        default: all["end"] = given["id"]!
        }
        message = try JSONSerialization.data(withJSONObject: all, options: .sortedKeys)
    }

    private static func number(_ text: String, for name: String) throws -> Double {
        guard let number = Double(text), number.isFinite else { throw Wrong(text: "--\(name) is a number") }
        return number
    }
}
