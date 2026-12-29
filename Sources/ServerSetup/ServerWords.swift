import Foundation
import RemoteHosts

/// What our own scripts have said on a server (`ServerScripts`). Greetings and complaints of others stand around it and are not read.
struct ServerWords {
    private static let mark = "notch-hub:"
    private let said: [String: String]

    init(_ printed: Data) {
        let lines = String(decoding: printed, as: UTF8.self).split(whereSeparator: \.isNewline).filter { $0.hasPrefix(Self.mark) }
        let pairs = lines.compactMap { line -> (String, String)? in
            let word = line.dropFirst(Self.mark.count)
            guard let equals = word.firstIndex(of: "=") else { return nil }
            return (String(word[..<equals]), String(word[word.index(after: equals)...]))
        }
        said = Dictionary(pairs) { $1 }
    }

    subscript(_ name: String) -> String? { said[name] }

    /// Which step has failed, where the script has said so. `agents` are those it had to do with.
    func failure(of agents: [ServerAgent]) -> SetUpFailure? {
        switch said["failed"] {
        case nil: nil
        case "folder": .folder
        case "helper": .helper
        case "plugin": .plugin(agents.filter { said["kept"] == nil || said["kept"] == $0.word }.map(\.name))
        default: .unclear
        }
    }

    var isDone: Bool { said["done"] == "yes" }
}
