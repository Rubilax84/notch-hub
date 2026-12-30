import Foundation
import HubStyle
import SwiftUI

/// What is left of the time of a card, quietly: in minutes, and by the second only in the last one. Drawn anew only when it says something else.
struct TimeLeft: View {
    let deadline: ContinuousClock.Instant?

    var body: some View {
        if let deadline {
            TimelineView(.explicit(Remaining.changes(until: deadline, from: .now, date: .now))) { _ in
                let left = Remaining(until: deadline, from: .now)
                Text(left.written)
                    .monospacedDigit()
                    .accessibilityLabel(left.spoken)
            }
            .font(.subheadline)
            .foregroundStyle(.quiet)
            .fixedSize()
        }
    }
}

/// How much is left, never more than there is.
enum Remaining: Equatable {
    case minutes(Int), seconds(Int)

    init(until deadline: ContinuousClock.Instant, from now: ContinuousClock.Instant) {
        let left = now.duration(to: deadline) / .seconds(1)
        self = left > 60 ? .minutes(Int(left / 60)) : .seconds(max(0, Int(left.rounded(.up))))
    }

    var written: String {
        switch self {
        case .minutes(let count): "\(count) min left"
        case .seconds(let count): "\(count) s left"
        }
    }

    var spoken: String {
        switch self {
        case .minutes(let count): count == 1 ? "1 minute left" : "\(count) minutes left"
        case .seconds(let count): count == 1 ? "1 second left" : "\(count) seconds left"
        }
    }

    /// When it says something else, by the clock on the wall, `date` being `now`: a moment after each full minute, and in the last one after each second.
    /// The last one never comes: once such a list is at its end, SwiftUI draws the view over and over and keeps a processor busy (macOS 27.3).
    static func changes(until deadline: ContinuousClock.Instant, from now: ContinuousClock.Instant, date: Date) -> [Date] {
        let left = now.duration(to: deadline) / .seconds(1)
        guard left > 0 else { return [date, .distantFuture] }
        let seconds = Array(0...Int(min(left, 60))), minutes = left >= 120 ? (2...Int(left / 60)).map { $0 * 60 } : []
        return [date] + (seconds + minutes).sorted(by: >).map { date.addingTimeInterval(left - Double($0) + moment) } + [.distantFuture]
    }

    /// Enough for a timer that comes a little early.
    private static let moment = 0.02
}
