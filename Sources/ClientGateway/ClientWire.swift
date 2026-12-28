import Activities
import Foundation

/// The messages as they travel: JSON, one question and one answer for each connection. Described in docs/clients.md.
enum ClientWire {
    static let version = 1
    static let limit = 16_384
    static let lifetime = Duration.seconds(60)

    private struct Message: Decodable {
        struct Shown: Decodable {
            let id: String
            let title: String
            let detail: String?
            let state: String?
            let progress: Double?
            let values: [[String]]?
            let buttons: [[String]]?
            let symbol: String?
            let ttl: Double?
        }

        let version: Int
        let from: String?
        let show: Shown?
        let end: String?
        let wait: String?
    }

    /// The message, and the name its program gives. `nil` for what is not understood.
    static func read(_ data: Data) -> (message: ClientMessage, from: String?)? {
        guard data.count <= limit, let it = try? JSONDecoder().decode(Message.self, from: data), it.version == version else { return nil }
        switch (it.show, it.end, it.wait) {
        case (let shown?, nil, nil): return activity(shown).map { (.show($0, lifetime: lifetime(shown.ttl)), it.from) }
        case (nil, let id?, nil): return (.end(id: id), it.from)
        case (nil, nil, let id?): return (.awaitPress(id: id), it.from)
        default: return nil
        }
    }

    static func write(_ reply: ClientReply) -> Data {
        var words: [String: Any] = ["version": version]
        switch reply {
        case .shown: words["status"] = "shown"
        case .ended: words["status"] = "ended"
        case .pressed(let id): (words["status"], words["button"]) = ("pressed", id)
        case .asked: words["status"] = "asked"
        case .refused(let why): (words["status"], words["why"]) = ("refused", why.rawValue)
        }
        return try! JSONSerialization.data(withJSONObject: words, options: .sortedKeys)
    }

    private static func activity(_ shown: Message.Shown) -> Activity? {
        guard let state = shown.state.map(Activity.State.init) ?? .working else { return nil }
        func pairs(_ lists: [[String]]?) -> [(String, String)] { (lists ?? []).filter { $0.count == 2 }.map { ($0[0], $0[1]) } }
        return Activity(
            id: shown.id, title: shown.title, detail: shown.detail, state: state, progress: shown.progress,
            values: pairs(shown.values), buttons: pairs(shown.buttons), symbol: shown.symbol
        )
    }

    /// The board sets the limits; here only what is no time at all is put right.
    private static func lifetime(_ seconds: Double?) -> Duration {
        seconds.flatMap { $0.isFinite ? .seconds(min(max($0, 0), 1_000_000)) : nil } ?? lifetime
    }
}
