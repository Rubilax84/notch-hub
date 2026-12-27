import CodeHosts
import Foundation

/// What the tile has room for: the most urgent, and how many wait for the user beside it.
struct CodeSummary {
    enum Front: Equatable {
        case row(CodeRow)
        /// There is nothing but what does not work.
        case notes([String])
    }

    struct Count: Equatable, Identifiable {
        let kind: CodeGroup.Kind
        let number: Int
        var id: CodeGroup.Kind { kind }
        var spoken: String {
            kind == .asked ? "\(number) \(number == 1 ? "review" : "reviews") requested" : "\(number) ready to merge"
        }
    }

    let front: Front
    let counts: [Count]

    /// `nil` when there is nothing to show.
    init?(_ list: CodeList, troubles: [CodeLogin: CodeTrouble]) {
        if let first = list.first {
            front = .row(first)
        } else if !troubles.isEmpty {
            front = .notes(CodeNotes(troubles).lines)
        } else {
            return nil
        }
        counts = [.asked, .ready].map { Count(kind: $0, number: list.count(of: $0)) }.filter { $0.number > 0 }
    }

    /// What it is about, and so its colour.
    var kind: CodeGroup.Kind {
        switch front {
        case .row(let row): row.state.kind
        case .notes: .rest
        }
    }

    func spoken(at now: Date, locale: Locale = .current) -> String {
        let first = switch front {
        case .row(let row): [row.state.title, row.item.title, row.shortPlace, row.time(at: now, locale: locale)]
        case .notes(let lines): ["Code"] + lines
        }
        return (first + counts.map(\.spoken)).joined(separator: ", ")
    }
}
