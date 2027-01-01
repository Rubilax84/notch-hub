import Core
import Foundation
import HubKit
import HubStyle
import NotchShell

/// The sessions as the overview has them: each that waits on a tile of its own, the last question of a turn on another,
/// the others together on one.
struct SessionTiles {
    static let waitingRoom = 2
    /// The more wait, the less room for the others, so that the tiles of other modules stay in sight.
    static func othersRoom(waiting: Int, isAsked: Bool = false) -> Int { max(4 - waiting - (isAsked ? 1 : 0), 1) }

    let waiting: ArraySlice<SessionRow>
    let moreWaiting: Int
    /// One alone, so that the living stay in sight.
    let asking: SessionRow?
    /// The living first, as the rows come: those that rest are the ones there is no room for.
    let others: ArraySlice<SessionRow>
    let moreOthers: Int
    /// Those that the list leaves out, since nothing happens in them.
    let resting: Int

    init(_ rows: [SessionRow], resting: Int = 0) {
        let waiting = rows.filter { $0.status == .waiting }, asking = waiting.count < Self.waitingRoom ? rows.first { $0.status == .asking } : nil
        let others = rows.filter { $0.status != .waiting && $0.id != asking?.id }
        self.waiting = waiting.prefix(Self.waitingRoom)
        self.asking = asking
        self.others = others.prefix(Self.othersRoom(waiting: waiting.count, isAsked: asking != nil))
        moreWaiting = waiting.count - self.waiting.count
        moreOthers = others.count - self.others.count
        self.resting = resting
    }

    /// `notes` tell what does not work. They stand below the sessions, or alone.
    /// `clear` takes away what those rows have to show.
    @MainActor
    func tiles(notes: [ListNote], clear: @escaping ([SessionRow]) -> Void, open: @escaping (Session, _ dismiss: () -> Void) -> Void) -> [ModuleTile] {
        var tiles = waiting.map { row in
            ModuleTile(id: "waiting \(row.id.session.source.key) \(row.id.session.value) \(row.id.processID)", width: .full, tint: .waiting, opensPage: true, label: { row.waitingWords(at: .now) }) { dismiss in
                WaitingTile(row: row) { open(row.session, dismiss) }
            }
        }
        if moreWaiting > 0 {
            let words = "+\(moreWaiting) waiting"
            tiles.append(ModuleTile(id: "more waiting", width: .full, tint: .waiting, opensPage: true, label: { words }) { _ in CountTile(status: .waiting, words: words) })
        }
        if let asking, let question = asking.question {
            tiles.append(ModuleTile(
                id: "asking \(asking.id.session.source.key) \(asking.id.session.value) \(asking.id.processID)", width: .full, tint: .waiting, isCalledFor: question.isNews, opensPage: true,
                label: { asking.questionWords }, putAway: { clear([asking]) }
            ) { dismiss in
                QuestionTile(row: asking, step: question.step) { open(asking.session, dismiss) }
            })
        }
        let more = (moreOthers > 0 ? ["\(moreOthers) more"] : []) + (resting > 0 ? ["\(resting) idle"] : [])
        if !others.isEmpty || !notes.isEmpty {
            let label = (["Sessions"] + more + notes.map(\.words)).joined(separator: ", ")
            tiles.append(ModuleTile(id: "others", width: .full, tint: SessionPage.tint, isCalledFor: others.contains(where: \.isAlarming), opensPage: true, label: { label }) { dismiss in
                OthersTile(rows: others, more: more.isEmpty ? nil : more.joined(separator: " · "), notes: notes, clear: clear) { open($0, dismiss) }
            })
        } else if resting > 0 {
            let words = "\(resting) idle \(resting == 1 ? "session" : "sessions")"
            tiles.append(ModuleTile(id: "resting", width: .full, tint: SessionPage.tint, isCalledFor: false, opensPage: true, label: { words }) { _ in CountTile(status: .idle, words: words) })
        }
        return tiles
    }
}

private extension SessionRow {
    /// Stopped or asking, and not seen yet: this is what the list has to tell.
    var isAlarming: Bool { (status == .stopped || status == .asking) && isNews }
    func waitingWords(at now: Date) -> String {
        ["\(session.name), \(session.id.source.called) is waiting for you", project, session.since.lasted(until: now)].compactMap(\.self).joined(separator: ", ")
    }
}
