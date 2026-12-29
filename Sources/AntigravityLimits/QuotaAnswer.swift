import Foundation
import Limits

/// What `agy usage --json` prints: groups of models, and for each the share that is left of its windows.
struct QuotaAnswer: Decodable {
    private struct Command: Decodable { let data: Quota }
    private struct Quota: Decodable { let groups: [Group] }
    private struct Group: Decodable {
        let name: String
        let buckets: [Bucket]?
    }
    private struct Bucket: Decodable {
        let window: String?
        let remaining_fraction: Double?
        let reset_time: String?
    }

    private let command: Command

    /// Empty where there are no limits. `nil` when it is anything else, as when nobody is signed in, or none of it is understood.
    static func windows(in printed: Data) -> [LimitWindow]? {
        guard let groups = (try? JSONDecoder().decode(QuotaAnswer.self, from: printed))?.command.data.groups else { return nil }
        let windows = groups.flatMap { group in (group.buckets ?? []).compactMap { window($0, of: name(group.name)) } }
        return windows.isEmpty && groups.contains { $0.buckets?.isEmpty == false } ? nil : windows
    }

    private static func window(_ bucket: Bucket, of models: String) -> LimitWindow? {
        guard let minutes = ["5h": 5 * 60, "weekly": LimitWindow.week][bucket.window ?? ""],
              let left = bucket.remaining_fraction, (0...1).contains(left) else { return nil }
        let resets = bucket.reset_time.flatMap { try? Date($0, strategy: .iso8601) }
        // Older versions wrote 1970 for "never".
        return LimitWindow(minutes: minutes, models: models, percent: (1 - left) * 100, resets: resets.flatMap { $0.timeIntervalSince1970 > 0 ? $0 : nil })
    }

    /// "Gemini Models" is "Gemini": every group is one of models.
    private static func name(_ name: String) -> String { name.replacing(#/ [Mm]odels$/#, with: "") }
}
