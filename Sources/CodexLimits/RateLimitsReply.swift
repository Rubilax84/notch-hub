import Foundation
import Limits

/// The answer to `account/rateLimits/read`, found among all that the app server prints, one message on each line.
/// Its form is in `codex app-server generate-json-schema`.
struct RateLimitsReply {
    private static let id = 2

    /// What it answers where there are no limits: with a key in place of an account, or when nobody is signed in. Another error is one of the way there.
    private static let hasNone = -32600

    /// Empty where there are none, `nil` when it could not find out.
    let windows: [LimitWindow]?

    /// `nil` while it has not come.
    init?(in printed: Data) {
        // What stands after the last end of a line is not whole yet.
        guard let end = printed.lastIndex(of: UInt8(ascii: "\n")) else { return nil }
        let reply = printed[..<end].split(separator: UInt8(ascii: "\n")).lazy
            .compactMap { try? JSONDecoder().decode(Message.self, from: $0) }.first { $0.id == Self.id && $0.method == nil }
        guard let reply else { return nil }
        windows = reply.error?.code == Self.hasNone ? [] : reply.result?.windows
    }

    private struct Message: Decodable {
        private enum Key: CodingKey { case id, method, result, error }
        let id: Int?
        let method: String?
        let result: Result?
        let error: Failure?

        init(from decoder: any Decoder) throws {
            let message = try decoder.container(keyedBy: Key.self)
            id = try? message.decode(Int.self, forKey: .id)
            method = try? message.decode(String.self, forKey: .method)
            result = try? message.decode(Result.self, forKey: .result)
            error = try? message.decode(Failure.self, forKey: .error)
        }
    }

    private struct Failure: Decodable { let code: Int }

    private struct Result: Decodable {
        let rateLimits: Snapshot
        /// The same and more, where the server is new enough.
        let rateLimitsByLimitId: [String: Snapshot]?

        var windows: [LimitWindow] {
            guard let all = rateLimitsByLimitId, !all.isEmpty else { return rateLimits.windows(of: nil) }
            return all.sorted { $0.key < $1.key }.flatMap { id, snapshot in
                snapshot.windows(of: id == "codex" ? nil : snapshot.limitName ?? id) // that one is for all models
            }
        }
    }

    private struct Snapshot: Decodable {
        let limitName: String?
        let primary: Window?
        let secondary: Window?

        func windows(of models: String?) -> [LimitWindow] {
            [primary, secondary].compactMap(\.self).compactMap { window in
                window.windowDurationMins.flatMap {
                    LimitWindow(minutes: $0, models: models, percent: window.usedPercent, resets: window.resetsAt.map(Date.init(timeIntervalSince1970:)))
                }
            }
        }
    }

    private struct Window: Decodable {
        let usedPercent: Double
        let windowDurationMins: Int?
        let resetsAt: Double?
    }
}
