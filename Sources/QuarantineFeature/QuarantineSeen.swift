import Foundation
import HubKit
import Quarantine

/// What of the quarantine the user is done with, by the marks that the hub keeps for all modules. envai is told nothing of it.
@MainActor
struct QuarantineSeen {
    private static let moved = "in quarantine", left = "left in place"
    private let marks: PutAway

    init(_ marks: PutAway) { self.marks = marks }

    /// Something new in it, and all of it is there again.
    func covers(_ shelf: QuarantineShelf) -> Bool {
        !(shelf.things.isEmpty && shelf.left.isEmpty) && all(of: shelf).allSatisfy { marks.has($0.id, $0.what) }
    }

    func put(_ shelf: QuarantineShelf) { all(of: shelf).forEach { marks.put($0.id, $0.what, at: .now) } }

    func takeBack() { marks.takeBack() }

    func settle(_ shelf: QuarantineShelf) {
        let here = all(of: shelf)
        marks.forget(at: .now) { mark in !here.contains { $0.id == mark.id && $0.what == mark.what } }
    }

    /// The place is all that is known of what was left, so what is new in it is told by nothing else.
    func forgetLeft() { marks.forget(at: .now) { $0.what == Self.left } }

    private func all(of shelf: QuarantineShelf) -> [(id: String, what: String)] {
        shelf.things.map { ($0.id, Self.moved) } + shelf.left.map { ($0.place, Self.left) }
    }
}
