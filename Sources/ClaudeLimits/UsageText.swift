import Foundation
import Limits

/// What Claude Code's `/usage` prints. It is text for people:
///
///     Current session: 19% used · 1h 28m of 5h · resets Dec 27 at 8:40pm (UTC)
///     Current week (all models): 57% used · day 6 of 7 · resets Dec 29 at 11am (UTC)
///     Current week (Fable): 11% used · resets Dec 29 at 11am (UTC)
///
/// so only what is written exactly so is taken. Whatever else it prints is passed over. A window that has not begun has no line: whoever has not
/// written to Claude for five hours is told of the week alone.
struct UsageText {
    private static let fiveHours = 5 * 60
    private static let allModels = "all models"

    /// Empty unless there is one of the whole account, and all that is said of those is understood.
    let windows: [LimitWindow]

    init(_ text: String, now: Date) {
        var short: [LimitWindow] = [], week: [LimitWindow] = [], ofModels: [String: [LimitWindow]] = [:]
        var isClear = true
        for line in text.split(whereSeparator: \.isNewline) {
            if line.hasPrefix("Current session") {
                guard let window = Self.window(line, after: "Current session: ", minutes: Self.fiveHours, now: now) else { isClear = false; continue }
                short.append(window)
            } else if let name = line.prefixMatch(of: #/Current week \(([^()]+)\): /#) {
                let models = name.1 == Self.allModels ? nil : String(name.1)
                guard let window = Self.window(line, after: name.0, minutes: LimitWindow.week, models: models, now: now) else {
                    if models == nil { isClear = false }
                    continue
                }
                if let models { ofModels[models, default: []].append(window) } else { week.append(window) }
            }
        }
        // One that is told twice is not understood.
        guard isClear, short.count <= 1, week.count <= 1, !(short + week).isEmpty else { windows = []; return }
        windows = short + week + ofModels.values.filter { $0.count == 1 }.flatMap(\.self).sorted { $0.models ?? "" < $1.models ?? "" }
    }

    private static func window(
        _ line: Substring, after name: some StringProtocol, minutes: Int, models: String? = nil, now: Date
    ) -> LimitWindow? {
        guard line.hasPrefix(name) else { return nil }
        let parts = line.dropFirst(name.count).split(separator: " · ").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let share = parts.first?.wholeMatch(of: #/([0-9]{1,6})% used/#), let percent = Double(share.1) else { return nil }
        let resets = parts.first { $0.hasPrefix("resets ") }.flatMap { ResetText($0.dropFirst("resets ".count), minutes: minutes, now: now)?.date }
        return LimitWindow(minutes: minutes, models: models, percent: percent, resets: resets)
    }
}
